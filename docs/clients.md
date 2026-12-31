# Which AI can use your phone

Unhand gives your AI an MCP address. This page says which AI apps really work with it, and how to add it to each.
Last checked: 31 December 2026. These products change every few weeks; if a step is no longer right, please open an issue.

## Two ways in

| | The AI signs in | The address with the key |
|---|---|---|
| Address | `https://mcp.unhand.dev/mcp/` and 10 characters | the same with 16 more: the key |
| Is it a secret? | no: only the AI you are adding gets in with it, for any other the iPhone asks you first ([more](#signing-in)) | **yes: whoever has it can use your phone**, and the phone doesn't ask |
| In the AI | **OAuth** | **No authentication** |
| Taking it away | one AI at a time: **AI** › the AI › **Remove access** | **AI** › **Address with the key** › **Change address**: ends it for every AI that has it |
| iPhone app, from the next beta on | the main way: the page of each AI gives this one | the second way: **?** › **Not connecting?** › **Use the key**, also at **AI** › **Address with the key** |
| Android app | not yet | the only way |

### Signing in

Choose your AI in Unhand and take the address there. For the next 15 minutes that AI is let in without a question, once. Nothing to type,
no number to compare.

At any other time, and for any other AI, the iPhone asks: "… wants to use this iPhone". Tap **Allow** only if you are adding it, otherwise
**Don’t Allow**. The question waits two minutes.

- If you chose **Another AI**, Unhand can't know its name, so the first one that signs in within the 15 minutes is let in.
- Unhand sees that it is ChatGPT, Claude or Gemini, but not whose account it is. If one is in the list at **AI** that you didn't add, tap it,
  then **Remove access**.

**In the iPhone app this comes with the next beta.** The app in the open beta today has only the address with the key, so until then
use the second way.

## What is proven

| AI | The AI signs in | The address with the key |
|---|---|---|
| [ChatGPT](#chatgpt), web and iPhone app | **pretended phone**, web only, Plus account: signed in, read the screen | **real iPhone**: reads, touches, sees screenshots; voice with ChatGPT Voice in the iPhone app |
| [Claude](#claude) app: web, desktop, mobile | **pretended phone**, web only, Max account: signed in, read the screen | not tried |
| [Claude Code](#claude-code) 2.1.354 | **pretended phone**: signed in, read the screen | **pretended phone**: reads, touches, sees screenshots |
| [Codex CLI](#codex-cli) 0.159.0 | **pretended phone**: signed in, reads, touches once you allow it, sees screenshots | **pretended phone**: reads, touches once you allow it, sees screenshots |
| [Antigravity CLI](#antigravity-cli) 1.6.6 | not tried | **pretended phone**: reads, touches, sees screenshots through a file it saves on your computer |
| [Gemini](#gemini) app: web, mobile, **USA and English only** | not tried | not tried |
| [Gemini CLI](#gemini-cli) 0.74.1 | not tried | connects; not tried with a model |
| Gemini CLI 0.53.0 | not tried | **does not work** (with Node 24.15): fails to connect to any HTTP server we tried |

- **Real iPhone**: used with the app on an iPhone. **No AI has signed in to the app on a real iPhone yet.**
- **Pretended phone**: the real AI and its model called our relay, with a program behind it that answers like a phone. In the column
  on the right it read the screen, pressed a button, took a screenshot, and named a number and a shape that were only in the picture.
  In the column on the left Codex did the same. The others only read the screen: touching and screenshots go the same way after the
  sign-in, but were not tried with them. All of them signed in while the page still showed a number to tap; without it, none was tried yet.
- **Not tried**: what this page says about it comes from the maker's own pages.

`<address>` below is the address from the Unhand app. The command-line tools save it as plain text in their settings. If it is the one
with the key, never add it to a project's settings that you share or commit.

## ChatGPT

**The AI signs in** (iPhone, from the next beta on):

1. In Unhand, choose ChatGPT and tap **Open chatgpt.com**. It copies the address and opens [chatgpt.com/plugins](https://chatgpt.com/plugins)
   in the browser. To do it on a computer: **?** › **On computer** sends the address and that page there.
2. Choose **Add** (**+**), then **Add custom MCP server**.
3. Name it Unhand, paste the address into **Server URL**, and leave **Authentication** on **OAuth**.
4. Confirm the warning and choose **Create as a plugin**.
5. Choose **Continue to Unhand**. A page says that it is connecting. If you took more than 15 minutes, open Unhand on the iPhone and tap
   **Allow**.

**With the key** (Android, the open beta of today, or when signing in doesn't work):

1. Copy the address with the key. On the iPhone, from the next beta on: **?** › **Not connecting?** › **Use the key** ›
   **Copy address**. Before that, the address the app gives you is the one with the key.
2. The same steps 2 to 4 as above, but change **Authentication** to **No authentication**.
3. Install the plugin. The phone doesn't ask you anything.

**Then, both ways:** in a chat, type `@` and pick the plugin. After that it also works in the ChatGPT app on your phone. For voice, set the
plugin's permission to **Allow all tools**: while you talk you can't confirm each step on the screen. Both were seen with the
key only.

Good to know:
- **Plans.** OpenAI's help page names only [Business and Enterprise/Edu](https://help.openai.com/en/articles/12584461), and its
  [developer page](https://developers.openai.com/api/docs/guides/developer-mode) names no plan at all. It works for us on a personal
  account, but [some Plus users did not have the option yet](https://community.openai.com/t/missing-add-custom-mcp-for-users/1407745)
  in October 2026. Look for **Add custom MCP server** before you count on it.
- **Adding works on the web only**, says the same help page.
- **Permissions**: [OpenAI's page about them](https://help.openai.com/en/articles/20001495).
- **Screenshots.** ChatGPT often calls tools from code. The picture then sits in the result, and the model sees it only after
  `image(...)`. The relay tells it so with every picture. If ChatGPT says that it can't see a screenshot, ask it to show the image block
  with `image(b)`.

## Claude Code

```sh
claude mcp add --transport http --scope user phone <address>
claude mcp login phone    # only for the address that signs in: opens the sign-in page
```

Where the address comes from: in the iPhone app, from the next beta on, choose **Another AI** and tap **Copy address**; that is the one
that signs in. The Android app gives you the first command with its address, the one with the key, already in it.

Then ask: "Read my phone's screen." Claude Code asks before it uses a tool for the first time. For a run without questions:

```sh
claude -p "Open Settings on my phone and tell me the iOS version" --allowedTools mcp__phone
```

Without `--allowedTools`, `claude -p` refuses every call to the phone. Remove it with `claude mcp remove --scope user phone`.

Good to know:
- Screenshots reach the model directly ([documented](https://code.claude.com/docs/en/mcp), and seen in our test with the key).
- If you use Claude Code with your claude.ai account, connectors that you added there show up here too, say the same docs.

## Codex CLI

```sh
codex mcp add phone --url <address>
```

The address comes from the same place as for [Claude Code](#claude-code). With the one that signs in, Codex sees that it has to and starts
at once: it opens the sign-in page, and prints its address in case no browser opens. If you missed it, `codex mcp login phone`
starts it again. With the key nothing opens.

Reading and screenshots work at once. Tools that change something need your approval, and `codex exec` can't ask, so it refuses them.
To allow them, add one line to `~/.codex/config.toml`:

```toml
[mcp_servers.phone]
url = "<address>"
default_tools_approval_mode = "approve"   # touches your phone without asking
```

Remove it with `codex mcp remove phone`. [OpenAI's page](https://learn.chatgpt.com/docs/extend/mcp?surface=cli) says that the
ChatGPT desktop app, the CLI and the IDE extension share these settings; we tried only the CLI.

## Antigravity CLI

Google's follow-up to Gemini CLI for personal accounts.

```sh
agy mcp add phone <address>
```

Tried only with the address with the key.

Remove it with `agy mcp remove phone`.

Good to know: it does not show a screenshot to the model but saves it as a file on your computer, and the model opens that file. If you
forbid it to read files, it can't see screenshots. The files stay in `~/.gemini/antigravity-cli/brain/`.

## Claude

The steps are from [Anthropic's help page](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp).
We tried them on the web, with the address that signs in and a pretended phone:

1. Open [claude.ai/customize/connectors](https://claude.ai/customize/connectors).
2. Choose **+ Add**, then **Add custom connector**.
3. Paste the address, then **Continue**. **Sign-in method** says **OAuth**, *Detected*: leave it, then **Add**, and connect it. If the
   iPhone asks, tap **Allow**.
   With the key, choose **No sign-in** instead, then **Add** (not tried).
4. In a chat, turn it on with **+** › **Connectors**.

Good to know:
- **Plans**: all, also Free, which is limited to one custom connector. On Team and Enterprise an owner has to add it.
- **Mobile**: the page counts the mobile apps among those that use connectors. It doesn't say whether you can add one there, but the
  iPhone app of Claude [says that it opens the link](https://claude.ai/.well-known/apple-app-site-association) to the form for a custom
  connector. From the next beta on, **Open Claude** in Unhand copies the address and opens that link. Not tried on a real iPhone yet.
- **Voice**: ["Claude can use the tools you've connected"](https://support.claude.com/en/articles/11101966-using-voice-mode) in voice
  mode. The page doesn't mention custom connectors.
- **Your own relay** has to be public, with HTTPS on port 443: Anthropic's servers call it, not your computer.
- Claude asks before it uses a tool; **Allow always** stops the questions for that tool.
- While the phone is away, Claude keeps the connector and says so. After you remove its access on the phone it shows **Reconnect**.

## Gemini

Not tried by us yet. From [Google's help page](https://support.google.com/gemini/answer/17209137?hl=en&co=GENIE.Platform%3DDesktop):

1. On a computer, open [gemini.google.com](https://gemini.google.com), then **Settings** › **Connected Apps**. If it isn't there, look
   under **Personal Intelligence**.
2. Under **Custom apps**, paste the address into the field **Add a custom app link to get started**. If you already have a custom app, choose
   **Add a custom app** first.
3. Choose **Next**, and follow the steps.
4. In a chat, type `@` and select the app. Google gives this as the way to make sure that Gemini uses it. The page doesn't say under which
   name the app is listed.

Good to know:
- **Who**: only people in the USA who are 18 or over, with a personal Google account, in English, and with History on. The page names no
  plan.
- **Mobile**: you add it on the web, and can then use it in the mobile app too.
- **It asks before every action** that changes something, and the page mentions no way to turn that off. Each touch would need your yes.
- The page doesn't say whether a server without sign-in, as with the key, is accepted, nor whether custom apps work in Gemini Live.

## Gemini CLI

```sh
gemini mcp add --transport http --scope user phone <address>
```

- Use a current version. 0.53.0 with Node 24.15 reported *Disconnected* for every HTTP server we tried, also for one that has nothing to do
  with Unhand; 0.74.1 connects.
- We checked only that it connects with the key, because the computer we tested on had no login for it.
- Google [replaced it with Antigravity CLI](https://geminicli.com/docs/get-started/authentication/) for the free tier and Google One users.

## Another AI

It has to support remote MCP servers over *Streamable HTTP*, and either sign in with OAuth or take a plain address without a sign-in: then
give it the address with the key. To see screenshots, it has to pass pictures from tools on to its model. If you got one to work, tell us which version and what you did.
