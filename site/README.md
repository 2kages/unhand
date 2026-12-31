# The website

Static pages: the main page, thirteen for one kind of visitor each (`one-thing`, `messy-hands`, `say-it`, …), and *Good to know*. Posts and videos
link to the thirteen; the menus don't. No framework, no JavaScript, no trackers, nothing loaded from other sites. The look and its rules:
[`design/DESIGN.md`](../design/DESIGN.md), section 13.

```sh
node site/build.mjs                                  # makes site/dist/
python3 -m http.server 8080 -d site/dist             # look at it
```

| | |
|---|---|
| `visitors.mjs` | the words of the thirteen pages. Its first lines say what each field is |
| `parts/visitor.html` | the frame around them: the headline and the drawn phone, the moment, a quote, what people tried, what the app does, what to know first, questions |
| `pages/` | the main page, *Good to know*, 404 |
| `parts/` | what pages share. `{{ … }}` is JavaScript, see `build.mjs` |
| `notes.json` | what a visitor has to know: benefit first, then what it takes, in plain words. All of them stand on *Good to know* |
| `config.mjs` | the product's name, addresses, the main page's title, videos, and the switches below |
| `site.css` | the site's own look. The styles of the drawn phone come from `design/mockups/`, only what it uses |
| `photos/` | `<page>-before`, `-room` and `-after`, 1248 × 832, WebP. Made with AI, and the page says so under each |
| `og/` | pictures for link previews. `site/og.sh` makes them again after a headline or a photo changed |
| `fonts/` | Fraunces, Nunito, Geist and Geist Mono (OFL), only the characters English needs |

## Say only what is true

There are no footnotes: a sentence has to be true as it stands. The build stops if

- *Good to know* leaves out a note of `notes.json`, or a page has no link to it;
- a drawn demo stands without the line "An illustration with made-up data, not a recording." below it;
- a photo is missing, stands without its line "Photo made with AI", or its page lacks the question "Are the pictures real?".

## Add a page

Add an entry to `visitors.mjs` and three photos to `photos/`. For a photo: `magick in.jpg -resize 1248x -strip -quality 74 photos/<page>-before.webp`.
Then `sh site/og.sh`.

## Change the name

1. `name`, `repo`, `url` and `testflight` in `config.mjs`, and the name in `visitors.mjs`.
2. `design/brand/`: the icon and both wordmarks, under the same file names.
3. `sh site/og.sh`.

## Put a video on a page

1. Put three files in `site/media/`: `say-it.mp4` (H.264), `say-it.webm` (VP9 or AV1) and `say-it.jpg`, the poster, in the same shape.
2. In `config.mjs`, add to `pages`: `"say-it": { video: { file: "say-it", ratio: "16/9" } }`, or `"9/16"` for a tall one.

It takes the place of the drawn phone in the first screen. Never put a staged recording there.

## At launch

In `config.mjs`:

- `launched: true` takes away `noindex`, from the pages and from the `X-Robots-Tag` header.
- `apk: true` once an Android APK is on GitHub Releases: shows the link, and what Android needs.

Then build and upload `site/dist/` to any host for static files. `_headers` is for Cloudflare Pages.
