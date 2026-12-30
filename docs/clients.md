# Which AI can use your phone

PhoneConnector gives your AI an MCP address. This page says which AI apps really work with it, and how to add it to each.
Last checked: 30 December 2026. These products change every few weeks; if a step is no longer right, please open an issue.

| AI | State | Reads and touches | Sees screenshots | Voice |
|---|---|---|---|---|
| [ChatGPT](#chatgpt), web and iPhone app | **proven with a real phone** | yes | yes | yes, ChatGPT Voice in the iPhone app |
| [Claude Code](#claude-code) 2.1.354 | **proven with a simulated phone** | yes | yes | not tried |
| [Codex CLI](#codex-cli) 0.159.0 | **proven with a simulated phone** | yes, once you allow it | yes | not tried |
| [Antigravity CLI](#antigravity-cli) 1.6.6 | **proven with a simulated phone** | yes | yes, through a file it saves on your computer | not tried |
| [Claude](#claude) app: web, desktop, mobile | documented only | expected | not known | documented for connected tools in general |
| [Gemini](#gemini) app: web, mobile | documented only, **USA and English only** | expected | not known | not documented |
| [Gemini CLI](#gemini-cli) 0.74.1 | connects; not tried with a model | not known | not known | – |
| Gemini CLI 0.53.0 | **does not work** (with Node 24.15): fails to connect to any HTTP server we tried | no | no | – |

- **Proven with a real phone**: used on an iPhone.
- **Proven with a simulated phone**: the real AI app and its model called our real relay, running on the same computer, with a
  pretended phone behind it. It read the screen, pressed a button, took a screenshot, and named a number and a shape that were only
  in the picture.
- **Documented only**: the maker says that it works. We have not tried it.

`<address>` below is the MCP address from the PhoneConnector app. **It is the key to your phone.** The command-line tools save it as
plain text in their settings, so never add it to a project's settings that you share or commit.

## ChatGPT

1. On a computer, open [chatgpt.com/plugins](https://chatgpt.com/plugins).
2. Choose **+**, then **Add custom MCP server**.
3. Give it a name, paste the address into **Server URL**, and choose **No authentication**.
4. Confirm the warning, choose **Create as a plugin**, and install the plugin.
5. For voice, set the plugin's permission to **Allow all tools**. While you talk you can't confirm each step on the screen.

In a chat, type `@` and pick the plugin. After that it also works in the ChatGPT app on your phone.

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
```

Then ask: "Read my phone's screen." Claude Code asks before it uses a tool for the first time. For a run without questions:

```sh
claude -p "Open Settings on my phone and tell me the iOS version" --allowedTools mcp__phone
```

Without `--allowedTools`, `claude -p` refuses every call to the phone. Remove it with `claude mcp remove --scope user phone`.

Good to know:
- Screenshots reach the model directly ([documented](https://code.claude.com/docs/en/mcp), and seen in our test).
- If you use Claude Code with your claude.ai account, connectors that you added there show up here too, say the same docs.

## Codex CLI

```sh
codex mcp add phone --url <address>
```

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

Remove it with `agy mcp remove phone`.

Good to know: it does not show a screenshot to the model but saves it as a file on your computer, and the model opens that file. If you
forbid it to read files, it can't see screenshots. The files stay in `~/.gemini/antigravity-cli/brain/`.

## Claude

Not tried by us yet. From [Anthropic's help page](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp):

1. Open [claude.ai/customize/connectors](https://claude.ai/customize/connectors).
2. Choose **+ Add**, then **Add custom connector**.
3. Paste the address, **Continue**, choose **No sign-in** as the sign-in method, then **Add**.
4. In a chat, turn it on with **+** › **Connectors**.

Good to know:
- **Plans**: all, also Free, which is limited to one custom connector. On Team and Enterprise an owner has to add it.
- **Mobile**: the page counts the mobile apps among those that use connectors. It doesn't say whether you can add one there.
- **Voice**: ["Claude can use the tools you've connected"](https://support.claude.com/en/articles/11101966-using-voice-mode) in voice
  mode. The page doesn't mention custom connectors.
- **Your own relay** has to be public, with HTTPS on port 443: Anthropic's servers call it, not your computer.
- Claude asks before it uses a tool; **Allow always** stops the questions for that tool.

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
- The page doesn't say whether a server without sign-in, like ours, is accepted, nor whether custom apps work in Gemini Live.

## Gemini CLI

```sh
gemini mcp add --transport http --scope user phone <address>
```

- Use a current version. 0.53.0 with Node 24.15 reported *Disconnected* for every HTTP server we tried, also for one that has nothing to do
  with PhoneConnector; 0.74.1 connects.
- We checked only that it connects, because the computer we tested on had no login for it.
- Google [replaced it with Antigravity CLI](https://geminicli.com/docs/get-started/authentication/) for the free tier and Google One users.

## Another AI

It has to support remote MCP servers over *Streamable HTTP*, take a plain address without a sign-in, and, to see screenshots, pass
pictures from tools on to its model. If you got one to work, tell us which version and what you did.
