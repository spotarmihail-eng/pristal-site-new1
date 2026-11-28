# Настройка Pristal API (Cloudflare Worker + D1)

Сайт уже содержит клиентские вызовы API и Worker, но backend не подключится, пока не будут созданы ресурсы Cloudflare и не заменены шаблонные значения.

## 1. Создать D1 и применить схему

Из каталога `backend/`:

```bash
npx wrangler login
npx wrangler d1 create pristal
```

Скопируйте выданный `database_id` в `backend/wrangler.toml` вместо `ВСТАВЬТЕ_ID_ИЗ_wrangler_d1_create`, затем выполните:

```bash
npx wrangler d1 execute pristal --remote --file=schema.sql
```

## 2. Заполнить настройки Worker

В `backend/wrangler.toml`:
- `ALLOWED_ORIGIN` — точный origin сайта, без завершающего слэша и без пути (например, `https://owner.github.io` или ваш домен).
- `DISCORD_CLIENT_ID` — Application ID того же Discord-приложения, которое использует кнопка входа на сайте.
- `database_id` — реальный ID созданной D1, не текст-заполнитель.

Не публикуйте токены и секреты в репозитории. Для режима подтверждения Minecraft-плагином задайте `PLUGIN_KEY` через `npx wrangler secret put PLUGIN_KEY`; в режиме `LINK_MODE = "simple"` он не требуется.

## 3. Развернуть API и подключить сайт

```bash
npx wrangler deploy
```

Скопируйте адрес Worker вида `https://pristal-api.<account>.workers.dev` в `config.js`:

```js
window.PRISTAL = {
  API: "https://ВАШ-WORKER.workers.dev",
  MC_SERVER: "pristal-lobbu.play-mc.fun"
};
```

После этого проверьте вход Discord, загрузку профиля, изменение никнейма и привязку Minecraft. Если `API` пустой, сайт намеренно переключается в локальный режим, и данные профиля не синхронизируются между посетителями/устройствами.

## 4. Что ещё требует внешней настройки

- В Discord Developer Portal должен быть добавлен точный OAuth Redirect URL сайта.
- Для подтверждения Minecraft-ника через игру нужен собранный плагин, установленный на сервере Paper/Spigot, и тот же `PLUGIN_KEY` в конфигурации плагина и Worker.
- Платежи DonatePay и выдача привилегий требуют отдельной настройки у платёжного провайдера и серверной интеграции. Сам статический сайт не может достоверно подтвердить платёж.
- Discord-новости пока не автоматизированы текущим workflow Pages; отдельный процесс синхронизации нужно реализовать и проверить.
