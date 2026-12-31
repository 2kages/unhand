// Everything that changes at launch, or when a video is ready, is here. The words of the 13 pages for visitors are in visitors.mjs.
// A new name: change `name`, `url`, `repo` and `testflight` here and the wordmark in design/brand/, then run og.sh.
const name = "Unhand", repo = "https://github.com/2kages/unhand";
export const site = {
  name,
  url: "https://unhand.dev", // for link previews and canonical links, no slash at the end
  repo,
  testflight: "https://testflight.apple.com/join/jqrFyWqC",
  clients: `${repo}/blob/main/docs/clients.md`, // which AI works
  launched: false, // true: search engines may list the site
  apk: false, // true: an Android APK is on GitHub Releases, and the pages say so
};

// The main page. For any page a video can take the place of the drawn demo, with the files media/<name>.mp4, .webm and .jpg (the poster):
//   "say-it": { video: { file: "say-it", ratio: "16/9" } }   or "9/16"
export const pages = {
  index: {
    title: `${name}: the ultimate replacement for Siri`,
    description: "The AI you already use can now use your iPhone: it reads the screen, taps, types and opens apps for you. Free and open source.",
    headline: "The ultimate replacement for Siri.",
    picture: "index",
  },
};
