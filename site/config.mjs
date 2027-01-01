// Everything that changes at launch, or when a film is ready, is here. The words of the 13 pages for visitors are in visitors.mjs.
// A new name: change `name`, `url`, `repo` and `testflight` here and the wordmark in design/brand/, then run og.sh.
const name = "Unhand", repo = "https://github.com/2kages/unhand";
export const site = {
  name,
  url: "https://unhand.dev", // for link previews and canonical links, no slash at the end
  repo,
  testflight: "https://testflight.apple.com/join/jqrFyWqC",
  clients: `${repo}/blob/main/docs/clients.md`, // which AI works
  bank: `Turn ${name} off before you open your bank or anything with a code, and close that app before you turn it on again.`, // the same sentence is in README.md
  launched: false, // true: search engines may list the site
  apk: false, // true: an Android APK is on GitHub Releases, and the pages say so
};

// The films, each on the page of its name, in the place of the drawn phone: media/<name>.mp4, .webm and .jpg (the poster). They are not in git, see README.md.
// shows: for those who can't see it. apps: which app in it is a copy, for the line below the film; the rest of that line is in build.mjs.
const messages = "Messages is a demo app that looks like the real one.";
const own = "The page is a demo page. Its “localhost” address works like that only in the simulator: on your iPhone, use your computer’s address or a preview link.";
export const films = {
  "sore-thumbs": { ratio: "9/16", shows: "A woman who is cooking asks for three messages to be answered. The AI asks before it sends, then types and sends them on the phone by itself.", apps: messages },
  "moms-phone": { ratio: "9/16", shows: "An older woman says that the text on her phone is too small. The AI makes it bigger in Settings by itself and opens Messages.", apps: `Settings is the real app. ${messages}` },
  "same-ai": { ratio: "9/16", shows: "A man asks for an address from a message to be saved. The AI finds it and types it into the contact by itself.", apps: `Contacts is the real app. ${messages}` },
  "say-it": { ratio: "9/16", shows: "A man who is stirring batter asks for a recipe’s ingredients in his notes. The AI reads them in Safari, opens Notes and types the list by itself.", apps: "Safari is the real app, and the recipe in it is a demo page. Notes is a demo app that looks like the real one." },
  "messy-hands": { ratio: "9/16", shows: "A woman with both hands in the dough asks for the next step. On the phone beside her the AI scrolls down the recipe by itself, and tells her step four.", apps: "Safari is the real app, and the recipe in it is a demo page." },
  "foreign-apps": { ratio: "9/16", shows: "A man asks in English for noodles with free delivery. The AI finds them on a page in Korean and puts one dish in his cart by itself. Nothing is ordered.", apps: "Safari is the real app, and the delivery service in it is a demo page." },
  "school-flyers": { ratio: "9/16", shows: "A father at a table full of flyers asks for the school dates in his calendar. The AI finds them in a mail and types Picture Day and Spirit Day into Calendar by itself.", apps: "Calendar is the real app. Mail is a demo app that looks like the real one." },
  "no-mac": { ratio: "9/16", shows: "A woman asks if anything in her shop’s checkout is cut off. The AI goes through it by itself and finds that Safari’s toolbar covers the Pay button. Nothing is paid.", apps: `Safari is the real app. ${own}` },
  "real-iphone": { ratio: "9/16", shows: "A man asks for dark mode, and if his page can still be read. The AI turns it on in Settings, looks at the page and says that the prices are nearly invisible.", apps: `Settings and Safari are the real apps. ${own}` },
  "no-api": { ratio: "9/16", shows: "A woman asks if there is room in next Thursday’s evening yoga, and to be booked in. The AI looks at the schedule, taps Book by itself and tells her the time.", apps: "Safari is the real app, and the yoga studio in it is a demo page." },
  "one-thing": { ratio: "9/16", shows: "A woman at her laptop asks where her parcel is. On the phone beside her the AI finds the mail by itself, tells her that the parcel comes today before six, and closes the app.", apps: "Mail is a demo app that looks like the real one." },
  "unanswered": { ratio: "9/16", shows: "A man says that someone is still waiting for his answer, and what he means. The AI finds the message, tells him what it would write and asks. After his yes it types the answer and sends it by itself.", apps: messages },
};

export const pages = {
  index: {
    title: `${name}: the ultimate replacement for Siri`,
    description: "The AI you already use can now use your iPhone: it reads the screen, taps, types and opens apps for you. Free.",
    headline: "The ultimate replacement for Siri.",
    picture: "index",
    film: "sore-thumbs",
  },
};
