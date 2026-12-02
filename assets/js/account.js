import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const CONFIG = window.PRISTAL_SUPABASE_CONFIG || {};
const isConfigured = typeof CONFIG.url === "string" && CONFIG.url.startsWith("https://") && !CONFIG.url.includes("YOUR_PROJECT") && typeof CONFIG.anonKey === "string" && CONFIG.anonKey.length > 20 && !CONFIG.anonKey.includes("YOUR_");
const $ = (id) => document.getElementById(id);
const authMessage = $("authMessage");
let supabase = null;
let currentUser = null;
let profile = null;
let cosmetics = [];
let ownedCosmetics = new Set();
let equippedCosmetics = {};
let badges = [];
let allBadges = [];
let currentCategory = "all";

function message(el, text, type = "") {
  if (!el) return;
  el.textContent = text || "";
  el.className = `message ${type}`.trim();
}
function escapeText(value) {
  return String(value ?? "");
}
function money(value) {
  return new Intl.NumberFormat("ru-RU", {style:"currency", currency:"RUB", maximumFractionDigits:2}).format(Number(value || 0));
}
function shortDate(value) {
  if (!value) return "—";
  return new Intl.DateTimeFormat("ru-RU", {day:"2-digit", month:"short", year:"numeric"}).format(new Date(value));
}
function xpProgress(totalXp) {
  let remaining = Math.max(0, Math.floor(Number(totalXp) || 0));
  let level = 1;
  let required = 100;
  while (remaining >= required) {
    remaining -= required;
    level += 1;
    required = 100 + ((level - 1) * 25);
  }
  return { level, current: remaining, required, percent: Math.min(100, (remaining / required) * 100) };
}
function setLoggedOut() {
  $("appContent").classList.add("hidden");
  $("authPanel").classList.remove("hidden");
  $("loginBtn").classList.remove("hidden");
  $("logoutBtn").classList.add("hidden");
  message(authMessage, isConfigured ? "Войди, чтобы открыть профиль." : "Сначала заполни supabase-config.js и настрой Discord OAuth по инструкции.", isConfigured ? "" : "err");
}
function badgeMarkup(badge, equipped = false) {
  const chip = document.createElement("span");
  chip.className = `badge-chip${equipped ? " equipped" : ""}`;
  chip.textContent = `${badge.icon || "✦"} ${badge.title || badge.badge_id || "Значок"}${equipped ? " · Надет" : ""}`;
  return chip;
}
function setProfileAvatar() {
  const equipped = equippedCosmetics.avatar;
  const item = cosmetics.find(x => x.id === equipped);
  const image = $("profileAvatar");
  image.src = item?.asset_path || profile?.avatar_url || "./assets/cosmetics/avatar-default.svg";
  image.onerror = () => { image.onerror = null; image.src = "./assets/cosmetics/avatar-default.svg"; };
}
async function loadAccount() {
  if (!supabase || !currentUser) return;
  message(authMessage, "Загружаем профиль…");
  await supabase.rpc("sync_own_discord_identity").catch(() => {});
  await supabase.rpc("refresh_own_badges").catch(() => {});

  const [profileRes, cosmeticsRes, ownedRes, equippedRes, badgesRes, catalogBadgesRes, txRes] = await Promise.all([
    supabase.from("profiles").select("*").eq("id", currentUser.id).single(),
    supabase.from("cosmetic_catalog").select("*").eq("is_active", true).order("price_prist"),
    supabase.from("user_cosmetics").select("item_id").eq("user_id", currentUser.id),
    supabase.from("equipped_cosmetics").select("category,item_id").eq("user_id", currentUser.id),
    supabase.from("user_badges").select("badge_id,earned_at,source,is_equipped,badge_catalog(id,title,description,badge_type,price_prist,icon)").eq("user_id", currentUser.id).order("earned_at", {ascending:true}),
    supabase.from("badge_catalog").select("*").eq("is_active", true).order("price_prist"),
    supabase.from("wallet_transactions").select("id,currency,amount,description,created_at").eq("user_id", currentUser.id).order("created_at", {ascending:false}).limit(40)
  ]);
  if (profileRes.error) throw profileRes.error;
  if (cosmeticsRes.error) throw cosmeticsRes.error;
  if (ownedRes.error) throw ownedRes.error;
  if (equippedRes.error) throw equippedRes.error;
  if (badgesRes.error) throw badgesRes.error;
  if (catalogBadgesRes.error) throw catalogBadgesRes.error;
  if (txRes.error) throw txRes.error;

  profile = profileRes.data;
  cosmetics = cosmeticsRes.data || [];
  ownedCosmetics = new Set((ownedRes.data || []).map(x => x.item_id));
  equippedCosmetics = Object.fromEntries((equippedRes.data || []).map(x => [x.category, x.item_id]));
  badges = badgesRes.data || [];
  allBadges = catalogBadgesRes.data || [];

  renderProfile();
  renderShop();
  renderBadges();
  renderTransactions(txRes.data || []);
  $("appContent").classList.remove("hidden");
  $("authPanel").classList.add("hidden");
  $("loginBtn").classList.add("hidden");
  $("logoutBtn").classList.remove("hidden");
  message(authMessage, "Профиль синхронизирован с Supabase.", "ok");
}
function renderProfile() {
  const equippedBadge = badges.find(x => x.is_equipped)?.badge_catalog;
  $("profileName").textContent = profile.display_name || profile.discord_username || "Игрок Pristal";
  $("discordId").textContent = `Discord ID: ${profile.discord_id || "не найден"}`;
  $("displayNameInput").value = profile.display_name || profile.discord_username || "";
  $("pristBalance").textContent = Number(profile.prist_balance || 0).toLocaleString("ru-RU");
  $("shopBalance").textContent = Number(profile.prist_balance || 0).toLocaleString("ru-RU");
  $("rubBalance").textContent = money(profile.rub_balance);
  $("rubTotal").textContent = money(profile.rub_credited_total);
  $("linkedDate").textContent = shortDate(profile.discord_linked_at);
  const xp = Number(profile.total_xp || 0);
  const progress = xpProgress(xp);
  $("levelText").textContent = `Уровень ${progress.level}`;
  $("xpText").textContent = `${progress.current} / ${progress.required} XP · Всего ${xp} XP`;
  $("xpProgress").style.width = `${progress.percent}%`;
  const badgeHolder = $("equippedBadge");
  badgeHolder.replaceChildren();
  if (equippedBadge) badgeHolder.append(badgeMarkup(equippedBadge, true));
  else badgeHolder.append(Object.assign(document.createElement("span"), {className:"muted", textContent:"Значок не выбран"}));
  setProfileAvatar();
  const background = cosmetics.find(x => x.id === equippedCosmetics.background);
  const panel = document.querySelector("#pane-profile");
  if (background) {
    panel.style.backgroundImage = `linear-gradient(rgba(15,10,26,.87),rgba(15,10,26,.93)),url("${background.asset_path}")`;
    panel.style.backgroundSize = "cover";
    panel.style.backgroundPosition = "center";
  } else {
    panel.style.backgroundImage = "";
  }
  const container = $("profileBadges");
  container.replaceChildren();
  if (!badges.length) container.innerHTML = '<div class="empty">Пока нет значков. После привязки Discord появится значок «Новичок».</div>';
  badges.forEach(row => {
    const badge = row.badge_catalog;
    if (!badge) return;
    const card = document.createElement("article");
    card.className = "badge-card";
    const icon = document.createElement("div"); icon.className="badge-icon"; icon.textContent=badge.icon || "✦";
    const title = document.createElement("h3"); title.textContent=badge.title;
    const desc = document.createElement("p"); desc.textContent=badge.description;
    const earned = document.createElement("div"); earned.className="price-tag"; earned.textContent=`Получен: ${shortDate(row.earned_at)}`;
    const btn = document.createElement("button"); btn.className=`btn ${row.is_equipped?"primary":""}`; btn.textContent=row.is_equipped?"Надет":"Надеть"; btn.disabled=!!row.is_equipped;
    btn.addEventListener("click",()=>runRpc("equip_badge",{p_badge_id:row.badge_id},"Значок надет."));
    card.append(icon,title,desc,earned,btn); container.append(card);
  });
}
function renderShop() {
  const grid = $("shopGrid"); grid.replaceChildren();
  const list = cosmetics.filter(item => currentCategory === "all" || item.category === currentCategory);
  list.forEach(item => {
    const card = document.createElement("article"); card.className="item-card";
    const preview = document.createElement("div"); preview.className="preview"; preview.style.background=item.preview_css || "linear-gradient(135deg,#4c1d95,#c084fc)";
    const img = document.createElement("img"); img.src=item.asset_path; img.alt=item.title; img.onerror=()=>img.remove(); preview.append(img);
    const title=document.createElement("h3"); title.textContent=item.title;
    const desc=document.createElement("p"); desc.textContent=item.description;
    const price=document.createElement("div"); price.className="price"; price.textContent=`${Number(item.price_prist).toLocaleString("ru-RU")} Prist`;
    const actions=document.createElement("div"); actions.className="item-actions";
    const btn=document.createElement("button"); btn.className=`btn ${ownedCosmetics.has(item.id)?"":"primary"}`;
    if (ownedCosmetics.has(item.id)) {
      const isOn=equippedCosmetics[item.category]===item.id;
      btn.textContent=isOn?"Надето":"Надеть"; btn.disabled=isOn;
      btn.addEventListener("click",()=>runRpc("equip_cosmetic",{p_item_id:item.id},"Украшение применено."));
    } else {
      btn.textContent="Купить";
      btn.addEventListener("click",()=>runRpc("purchase_cosmetic",{p_item_id:item.id},"Покупка успешна."));
    }
    actions.append(btn); card.append(preview,title,desc,price,actions); grid.append(card);
  });

  if (currentCategory === "all" || currentCategory === "badge") {
    allBadges.filter(badge => badge.badge_type === "shop").forEach(badge => {
      const owned = badges.find(x => x.badge_id === badge.id);
      const card = document.createElement("article"); card.className="item-card";
      const preview = document.createElement("div"); preview.className="preview";
      preview.style.background="linear-gradient(135deg,#31204d,#8b5cf6)";
      const icon = document.createElement("span"); icon.textContent=badge.icon || "✦"; icon.style.fontSize="54px"; preview.append(icon);
      const title=document.createElement("h3"); title.textContent=badge.title;
      const desc=document.createElement("p"); desc.textContent=badge.description;
      const price=document.createElement("div"); price.className="price"; price.textContent=`${Number(badge.price_prist).toLocaleString("ru-RU")} Prist`;
      const actions=document.createElement("div"); actions.className="item-actions";
      const btn=document.createElement("button"); btn.className=`btn ${owned?"":"primary"}`;
      btn.textContent=owned?"Уже в коллекции":"Купить";
      btn.disabled=!!owned;
      if (!owned) btn.addEventListener("click",()=>runRpc("purchase_badge",{p_badge_id:badge.id},"Значок куплен и добавлен в коллекцию."));
      actions.append(btn); card.append(preview,title,desc,price,actions); grid.append(card);
    });
  }
  if (!grid.children.length) grid.innerHTML='<div class="empty">В этой категории пока нет предметов.</div>';
}
function renderBadges() {
  const grid=$("badgesGrid"); grid.replaceChildren();
  allBadges.forEach(badge=>{
    const owned=badges.find(x=>x.badge_id===badge.id);
    const card=document.createElement("article"); card.className="badge-card";
    const icon=document.createElement("div"); icon.className="badge-icon"; icon.textContent=badge.icon || "✦";
    const title=document.createElement("h3"); title.textContent=badge.title;
    const desc=document.createElement("p"); desc.textContent=badge.description;
    const cost=document.createElement("div"); cost.className="price-tag";
    cost.textContent=badge.badge_type==="shop"?`Цена: ${Number(badge.price_prist).toLocaleString("ru-RU")} Prist`:"Выдаётся системой автоматически";
    const btn=document.createElement("button"); btn.className=`btn ${owned?"":"primary"}`;
    if (owned) { btn.textContent=owned.is_equipped?"Надет":"Уже в коллекции"; btn.disabled=true; }
    else if (badge.badge_type==="shop") { btn.textContent=`Купить за ${badge.price_prist} Prist`; btn.addEventListener("click",()=>runRpc("purchase_badge",{p_badge_id:badge.id},"Значок куплен и добавлен в коллекцию.")); }
    else { btn.textContent="Получается автоматически"; btn.disabled=true; }
    card.append(icon,title,desc,cost,btn); grid.append(card);
  });
}
function renderTransactions(items) {
  const list=$("transactionList"); list.replaceChildren();
  if (!items.length) { list.innerHTML='<div class="empty">Операций пока нет. Здесь появятся история начислений и покупок.</div>'; return; }
  items.forEach(item=>{
    const row=document.createElement("div"); row.className="tx";
    const left=document.createElement("div"); const title=document.createElement("b"); title.textContent=item.description;
    const date=document.createElement("small"); date.textContent=`${item.currency} · ${new Date(item.created_at).toLocaleString("ru-RU")}`; left.append(title,date);
    const amount=document.createElement("strong"); const positive=Number(item.amount)>=0; amount.className=positive?"plus":"minus"; amount.textContent=`${positive?"+":""}${Number(item.amount).toLocaleString("ru-RU")} ${item.currency}`;
    row.append(left,amount); list.append(row);
  });
}
async function runRpc(name,args,successText) {
  message($("profileMessage"),"Выполняем операцию…");
  try {
    const {error}=await supabase.rpc(name,args);
    if(error) throw error;
    message($("profileMessage"),successText,"ok");
    await loadAccount();
  } catch(error) { message($("profileMessage"),error.message || "Операция не выполнена.","err"); }
}
async function start() {
  if (!isConfigured) { setLoggedOut(); $("loginBtn").disabled=true; return; }
  supabase=createClient(CONFIG.url,CONFIG.anonKey,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});
  supabase.auth.onAuthStateChange(async (_event, session)=>{
    currentUser=session?.user || null;
    if (!currentUser) { setLoggedOut(); return; }
    try { await loadAccount(); } catch(error) { message(authMessage,error.message || "Не удалось загрузить профиль. Проверь SQL-инструкцию.","err"); }
  });
  const {data,error}=await supabase.auth.getSession();
  if(error) throw error;
  currentUser=data.session?.user || null;
  if(currentUser) {
    try { await loadAccount(); } catch(error) { message(authMessage,error.message || "Не удалось загрузить профиль.","err"); }
  } else setLoggedOut();
}

$("loginBtn").addEventListener("click",async()=>{
  if(!supabase) return;
  message(authMessage,"Перенаправляем в Discord…");
  const redirectTo=`${window.location.origin}${window.location.pathname}`;
  const {error}=await supabase.auth.signInWithOAuth({provider:"discord",options:{redirectTo}});
  if(error) message(authMessage,error.message,"err");
});
$("logoutBtn").addEventListener("click",async()=>{ if(supabase) await supabase.auth.signOut(); });
$("saveNameBtn").addEventListener("click",async()=>{
  if(!supabase || !currentUser) return;
  const name=$("displayNameInput").value.trim();
  if(name.length<2 || name.length>32) { message($("profileMessage"),"Имя профиля должно содержать от 2 до 32 символов.","err"); return; }
  const {error}=await supabase.from("profiles").update({display_name:name}).eq("id",currentUser.id);
  if(error) message($("profileMessage"),error.message,"err");
  else { message($("profileMessage"),"Имя профиля сохранено.","ok"); await loadAccount(); }
});
document.querySelectorAll(".tab").forEach(button=>button.addEventListener("click",()=>{
  document.querySelectorAll(".tab").forEach(x=>x.classList.toggle("active",x===button));
  document.querySelectorAll(".pane").forEach(x=>x.classList.toggle("active",x.id===`pane-${button.dataset.tab}`));
}));
document.querySelectorAll(".filter").forEach(button=>button.addEventListener("click",()=>{
  document.querySelectorAll(".filter").forEach(x=>x.classList.toggle("active",x===button));
  currentCategory=button.dataset.category; renderShop();
}));
start().catch(error=>{setLoggedOut();message(authMessage,error.message || "Не удалось инициализировать Supabase.","err");});
