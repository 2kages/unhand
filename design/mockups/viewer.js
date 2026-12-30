// What index.html and screen.html have in common: which system, which language, light or dark. The iPhone app has its own pages, in ios/.
const ask = new URLSearchParams(location.search);
const choice = { os: "ios", mode: matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light", lang: "en" };
for (const key of Object.keys(choice)) choice[key] = ask.get(key) ?? sessionStorage.getItem(key) ?? choice[key];

const CHOICES = { os: [["ios", "iOS"], ["android", "Android"]], mode: [["light", "Light"], ["dark", "Dark"]], lang: [["en", "English"], ["vi", "Tiếng Việt"]] };

function apply() {
  if (choice.os === "ios") { const { mode, lang } = choice; sessionStorage.removeItem("os"); location.replace(`ios/index.html?${new URLSearchParams({ mode, lang })}${location.hash}`); return; }
  os = choice.os;
  lang = choice.lang === "vi" ? 1 : 0;
  document.documentElement.dataset.mode = document.documentElement.dataset.theme = choice.mode;
  document.documentElement.lang = choice.lang;
  for (const key of Object.keys(choice)) sessionStorage.setItem(key, choice[key]);
}
function phone(id) {
  const box = document.createElement("div");
  box.className = `phone ${os}`;
  box.dataset.theme = choice.mode;
  box.innerHTML = draw(id);
  return box;
}
function controls(place, changed) {
  place.innerHTML = Object.entries(CHOICES).map(([key, all]) => `<span class="choice">${all.map(([value, name]) => `<button data-key="${key}" data-value="${value}" aria-pressed="${choice[key] === value}">${name}</button>`).join("")}</span>`).join("");
  place.onclick = ({ target: { dataset } }) => {
    if (!dataset.key) return;
    choice[dataset.key] = dataset.value;
    apply();
    controls(place, changed);
    changed();
  };
}
apply();

// The real screenshots of a setup page: a tap on one brings it to the middle, and the dots follow.
document.addEventListener("click", (event) => event.target.closest(".reel figure")?.scrollIntoView({ behavior: "smooth", inline: "center", block: "nearest" }));
document.addEventListener("scroll", ({ target }) => {
  if (!target.classList?.contains("reel")) return;
  const middle = target.scrollLeft + target.clientWidth / 2, at = [...target.children].findIndex((figure) => figure.offsetLeft + figure.offsetWidth > middle);
  [...target.nextElementSibling?.children ?? []].forEach((dot, i) => dot.classList.toggle("on", i === at));
}, true);
