// Настройки сайта для профилей и привязки Minecraft.
// API — адрес вашего Cloudflare Worker (см. README, раздел «Профили и привязка Minecraft»), без слэша на конце.
// Пока API пустой, сайт работает в ЛОКАЛЬНОМ режиме: профиль и привязка ника хранятся в браузере посетителя, плагин и сервер не нужны.
window.PRISTAL = {
  API: "",
  MC_SERVER: "pristal-lobbu.play-mc.fun",
  // Supabase public settings. The anon key is designed for frontend use with RLS enabled.
  SUPABASE_URL: "",
  SUPABASE_ANON_KEY: ""
};
