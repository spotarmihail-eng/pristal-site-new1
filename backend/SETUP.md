# Настройка Pristal API и автоматизации

В репозитории есть статический сайт для GitHub Pages, Cloudflare Worker с D1 для общих профилей и привязки Minecraft, а также GitHub Actions для публикации сайта и обновления Discord-ленты. Внешние ресурсы и секреты нужно создать в своих аккаунтах — их нельзя безопасно подставить автоматически.

## 1. Подключить GitHub Pages

1. Откройте **Settings → Pages** в репозитории.
2. В разделе **Build and deployment** выберите **GitHub Actions**.
3. Проверьте, что workflow `.github/workflows/static.yml` имеет доступ к GitHub Pages.
4. После слияния изменений в `main` workflow опубликует сайт. Само наличие ветки или pull request сайт не обновляет.

## 2. Подключить Discord-ленту новостей

Workflow `.github/workflows/static.yml` обновляет `discord-news.json` перед каждой публикацией и по расписанию каждые 10 минут.

1. Создайте Discord-бота в Discord Developer Portal.
2. Добавьте бота на сервер и выдайте ему права **View Channel** и **Read Message History** в канале новостей.
3. В GitHub откройте **Settings → Secrets and variables → Actions → New repository secret**.
4. Создайте секрет `DISCORD_BOT_TOKEN` и вставьте токен бота. Не публикуйте его в файлах и не отправляйте в чат.
5. При необходимости добавьте repository variable `DISCORD_NEWS_CHANNEL_ID` с ID канала. Если переменная отсутствует, используется значение по умолчанию в `scripts/sync_discord_news.py`.
6. Запустите workflow вручную через **Actions → Deploy Pristal to GitHub Pages → Run workflow** и проверьте результат.

Если секрет не задан, сайт продолжит публиковаться, но покажет уведомление, что лента не настроена. Если Discord API временно недоступен, скрипт сохраняет предыдущую успешную ленту, если она есть.

## 3. Создать Cloudflare D1

Из каталога `backend/` выполните:

```bash
npx wrangler login
npx wrangler d1 create pristal
```

Скопируйте реальный `database_id` из ответа и замените шаблон в `backend/wrangler.toml`. Затем примените схему:

```bash
npx wrangler d1 execute pristal --remote --file=schema.sql
```

## 4. Настроить и развернуть Worker

В `backend/wrangler.toml` задайте:

- `ALLOWED_ORIGIN` — точный origin опубликованного сайта, без пути и завершающего слэша. Например, для сайта на GitHub Pages это origin вида `https://<owner>.github.io`.
- `DISCORD_CLIENT_ID` — Application ID Discord-приложения, которое использует сайт.
- `database_id` — реальный ID созданной D1, не шаблон.

По умолчанию `LINK_MODE = "simple"`: ник вводится вручную и не подтверждается игровым сервером. Для подтверждения через Minecraft-плагин переключите режим на `plugin`, установите плагин на Paper/Spigot и задайте один и тот же секрет в Worker и конфигурации плагина:

```bash
npx wrangler secret put PLUGIN_KEY
npx wrangler deploy
```

Не коммитьте `PLUGIN_KEY`, Discord bot token или другие секреты. Worker проверяет браузерный `Origin` по `ALLOWED_ORIGIN`; не оставляйте шаблонное значение.

## 5. Подключить сайт к Worker

После deploy Cloudflare покажет URL Worker вида `https://pristal-api.<account>.workers.dev`. Укажите его в `config.js`:

```js
window.PRISTAL = {
  API: "https://ВАШ-WORKER.workers.dev",
  MC_SERVER: "pristal-lobbu.play-mc.fun"
};
```

В Discord Developer Portal добавьте точный OAuth Redirect URL сайта (URL главной страницы без параметров). Client ID в Discord OAuth на сайте и `DISCORD_CLIENT_ID` Worker должны совпадать.

После подключения проверьте:
- вход через Discord;
- загрузку профиля на странице `profile.html`;
- сохранение никнейма и аватара;
- привязку и отвязку Minecraft;
- подтверждение командой `/link CODE`, если включён `LINK_MODE = "plugin"`.

Если `API` в `config.js` пустой, сайт работает в локальном режиме: данные профиля сохраняются только в браузере посетителя и не синхронизируются между устройствами.

## 6. Платежи и выдача привилегий

Витрина DonatePay и корзина на сайте сами по себе не подтверждают платёж и не выдают привилегии на сервере. Для полноценной автоматической выдачи нужны настроенные уведомления/webhook платёжного провайдера, серверная проверка подписи уведомления, защита от повторной обработки платежа и интеграция с консолью/плагином Minecraft. До реализации этой части проверяйте заказы вручную через Discord и не обещайте автоматическую выдачу.

## Что нельзя завершить только изменением файлов репозитория

Для реального запуска необходимы доступ к вашему Cloudflare аккаунту (создание D1 и Worker), Discord Developer Portal (OAuth и бот), секрет `DISCORD_BOT_TOKEN` в GitHub и, если нужна автоматическая выдача донатов, доступ к платёжному провайдеру и Minecraft-серверу. Не отправляйте пароли или токены в переписку; добавляйте их непосредственно в соответствующие панели настроек.
