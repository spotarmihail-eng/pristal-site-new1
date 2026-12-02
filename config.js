// Настройки сайта Pristal.
// API — адрес прежнего Cloudflare Worker, если он ещё используется другими функциями.
// Авторизация Discord, профили, уровни, значки, Prist и магазин используют Supabase.
window.PRISTAL = {
  API: "",
  MC_SERVER: "pristal-lobbu.play-mc.fun",
  // Supabase public settings. The anon key is designed for frontend use with RLS enabled.
  SUPABASE_URL: "",
  SUPABASE_ANON_KEY: ""
};
