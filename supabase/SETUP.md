# Настройка Supabase для Pristal

## 1. Создать проект и Discord OAuth

1. Создайте проект в Supabase.
2. Откройте Authentication → Providers → Discord и включите Discord.
3. В Discord Developer Portal создайте OAuth2 application и добавьте Redirect URL, который показывает Supabase в настройках Discord provider (обычно https://<project-ref>.supabase.co/auth/v1/callback).
4. В Supabase → Authentication → URL Configuration добавьте URL сайта в Site URL и Redirect URLs, например https://spotarmihail-eng.github.io/pristal-site-new1/**.
5. Скопируйте Project URL и anon/public key в config.js в репозитории. Service role key НИКОГДА не помещайте в frontend, GitHub Pages или переписку.

## 2. Создать таблицы

Откройте SQL Editor в Supabase, вставьте целиком файл supabase/schema.sql и выполните. Скрипт создаёт профили, Discord ID, XP/уровни, автоматические значки, каталог косметики, инвентарь, Prist-кошелёк и историю пополнений в рублях. RLS защищает пользовательские данные.

Профиль создаётся автоматически после первого успешного OAuth-входа. Значок «Новичок» выдаётся при регистрации. Значок «Уверенный пользователь» выдаётся после шести календарных месяцев. Функция sync_my_pristal_badges вызывается при загрузке профиля; для автоматической выдачи без посещения сайта настройте ежедневный pg_cron job из комментария в конце SQL.

## 3. Настроить сайт

В config.js заполните:
- SUPABASE_URL — Project URL
- SUPABASE_ANON_KEY — anon/public key (это публичный ключ, доступ к данным ограничен RLS)

Discord OAuth redirect для браузера — точный URL страницы profile.html. Убедитесь, что этот адрес разрешён в Supabase Redirect URLs.

## 4. Важные правила экономики

- Prist начисляется только доверенным сервером/администратором. Не выдавайте пользователю право самостоятельно менять prist_balance.
- grant_prist_xp доступна только service_role. Вызывайте её из защищённого backend после проверки игровых событий Minecraft (например, Paper-плагином). Никогда не кладите service_role в браузер.
- admin_credit_rubles доступна только service_role. Вызывайте её только после проверки подписи платёжного webhook или вручную из защищённого серверного инструмента. Сумма «Зачислено рублей» отражает только подтверждённые записи ruble_credits.
- Покупка украшений атомарна: сервер проверяет цену из каталога, блокирует кошелёк, списывает Prist и создаёт запись инвентаря в одной транзакции.
- Покупка значка из магазина не выдаёт системные значки за достижения. Она создаёт отдельную запись в инвентаре с ценой покупки.

## 5. Что ещё потребуется для полноценного запуска

Без ваших секретов я могу подготовить файлы, но не могу подключить Supabase-проект за вас. Для реальной работы заполните ключи в config.js и включите Discord provider. Для начисления XP/Prist и пополнения рублей потребуется доверенный backend или Minecraft-плагин с service_role secret в серверном окружении. Не присылайте service_role key в чат.

## 6. Начисление XP и Prist с доверенного сервера

В репозитории есть Edge Function `supabase/functions/economy-event/index.ts`. Она принимает только серверные события с заголовком `X-Plugin-Key` и умеет выдавать XP или Prist. Клиентский браузер не может вызывать эти начисления.

1. Установите Supabase CLI и выполните `supabase login`.
2. Из корня репозитория привяжите проект: `supabase link --project-ref <PROJECT_REF>`.
3. Установите секреты непосредственно в Supabase:
   ```bash
   supabase secrets set SUPABASE_SERVICE_ROLE_KEY=<SERVICE_ROLE_KEY> PRISTAL_PLUGIN_KEY=<LONG_RANDOM_SECRET>
   ```
   Не записывайте эти значения в файлы и не отправляйте их в чат.
4. Разверните функцию: `supabase functions deploy economy-event`.
5. Minecraft-плагин или другой доверенный backend отправляет POST на `https://<PROJECT_REF>.supabase.co/functions/v1/economy-event` с заголовками `Content-Type: application/json` и `X-Plugin-Key: <PLUGIN_KEY>`.

Примеры тела:
```json
{"action":"xp","user_id":"SUPABASE_AUTH_USER_UUID","amount":25,"reason":"playtime","reference":"minecraft:session:UNIQUE_EVENT_ID"}
{"action":"prist","user_id":"SUPABASE_AUTH_USER_UUID","amount":50,"reason":"daily_reward","reference":"daily:USER:2026-12-02"}
```

`reference` должен быть уникальным идентификатором события — повторный запрос не должен начислять награду второй раз. Используйте Supabase Auth UUID пользователя, а не Discord snowflake, в поле `user_id`.

## 7. Пополнения реальными рублями

Показатель «Зачислено рублей» суммирует только записи `ruble_credits`, добавленные серверной функцией `admin_credit_rubles`. Для реальных платежей ещё нужно выбрать платёжного провайдера и реализовать webhook, который проверяет подпись провайдера, сумму, валюту, статус оплаты и уникальность транзакции. Не вызывайте эту функцию из браузера и не считайте переход по ссылке или возврат пользователя на сайт подтверждением оплаты.

До подключения такого webhook показатель будет 0. Администраторское зачисление возможно только из доверенного server-side окружения с service_role key.
