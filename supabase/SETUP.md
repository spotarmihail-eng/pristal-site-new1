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
