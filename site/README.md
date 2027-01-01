# The website

Static pages: the main page, one for each kind of visitor (`one-thing`, `sore-thumbs`, …), and *Good to know*. Posts and videos
link to those; the menus don't. A page with `hidden` in `visitors.mjs` is not built, and its address leads to the main page. No framework, no JavaScript, no trackers, nothing loaded from other sites. The look and its rules:
[`design/DESIGN.md`](../design/DESIGN.md), section 13.

```sh
node site/build.mjs                                  # makes site/dist/
python3 -m http.server 8080 -d site/dist             # look at it
```

| | |
|---|---|
| `visitors.mjs` | the words of the pages for visitors. Its first lines say what each field is |
| `parts/visitor.html` | the frame around them: the headline and the drawn phone, the moment, a quote, what people tried, what the app does, what to know first, questions |
| `pages/` | the main page, *Good to know*, 404 |
| `parts/` | what pages share. `{{ … }}` is JavaScript, see `build.mjs` |
| `privacy.mjs` | the privacy page in English and Vietnamese, the only page in two languages. Change both, and the date |
| `notes.json` | what a visitor has to know: benefit first, then what it takes, in plain words. All of them stand on *Good to know* |
| `config.mjs` | the product's name, addresses, the main page's title, the films, and the switches below |
| `site.css` | the site's own look. The styles of the drawn phone come from `design/mockups/`, only what it uses |
| `photos/` | `<page>-before`, `-room` and `-after`, 1248 × 832, WebP. Made with AI, and the page says so under each |
| `og/` | pictures for link previews. `site/og.sh` makes them again after a headline or a photo changed |
| `fonts/` | Fraunces, Nunito, Geist and Geist Mono (OFL), only the characters English needs. `*-vi`: the letters that Vietnamese adds, for the privacy page |

## Say only what is true

There are no footnotes: a sentence has to be true as it stands. The build stops if

- *Good to know* leaves out a note of `notes.json`, or a page has no link to it;
- a drawn demo stands without the line "An illustration with made-up data, not a recording." below it;
- a film stands without the line that says how it was made, or its page doesn't say so at the question "Are the pictures real?";
- a photo is missing, stands without its line "Photo made with AI", or its page lacks the question "Are the pictures real?".

## Add a page

Add an entry to `visitors.mjs` and three photos to `photos/`. For a photo: `magick in.jpg -resize 1248x -strip -quality 74 photos/<page>-before.webp`.
Then `sh site/og.sh`.

The film and the three photos of a page show the same person.

**A phone is about 15 cm tall:** as long as a hand, about one and a half mugs, at most three quarters of a 13-inch laptop screen's height, smaller than a
cooking pot's width. Measure it in pixels against an object at the same distance before a photo is used: over 17 cm, it is not. The screen need not be readable; never enlarge
the phone.

## Change the name

1. `name`, `repo`, `url` and `testflight` in `config.mjs`, and the name in `visitors.mjs`.
2. `design/brand/`: the icon and both wordmarks, under the same file names.
3. `sh site/og.sh`.

## Put a film on a page

1. Put three files in `site/media/`: `say-it.mp4` (H.264, at most 4 MB), `say-it.webm` (VP9 and Opus, 3 MB) and `say-it.jpg`, the poster (150 KB), in
   the same shape.
2. Add it to `films` in `config.mjs`. It takes the place of the drawn phone on the page of that name. The main page shows the one that `pages.index` names.

What the AI does on the phone in a film has to be a real run, and something that the app can do. Everything else in it may be staged, and the line below
the film says how it was made. If that line isn't true for a film, change it for that one or leave the film out. The visitor starts it: no autoplay.

**The films are not in git:** they would weigh many times what the rest does, and each new cut would stay in the history. They are uploaded with the site.
Without them the build puts the drawn phone there and says so; `node site/build.mjs --live`, for a deploy, stops instead.

## At launch

In `config.mjs`:

- `launched: true` takes away `noindex`, from the pages and from the `X-Robots-Tag` header.
- `apk: true` once an Android APK is on GitHub Releases: shows the link, and what Android needs.

Then build and upload `site/dist/` to any host for static files. `_headers` is for Cloudflare Pages.
