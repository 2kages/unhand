# Which AI can use your phone

Unhand gives your AI an MCP address. This page says which AI apps really work with it, and how to add it to each.
Last checked: 31 December 2026. These products change every few weeks; if a step is no longer right, please open an issue.

## The address is the key

| | |
|---|---|
| The address | `https://mcp.unhand.dev/mcp/` and 26 characters; the key is in it |
| Is it a secret? | **Yes. Whoever has it can use your phone** while Unhand is switched on, and the phone doesn't ask. Give it only to your own AI |
| In the AI | **No authentication**, or whatever it calls an address without a sign-in |
| Where you find it | Choose your AI in the app: the button there copies it. The iPhone app calls it your key. To get it again there: **Connect** › **Connect another AI** |
| Shutting an AI out | **Change key** on the iPhone in **Settings**, **Change address** on Android in **Settings**. The old address stops, for **every** AI that has it. Then add the new one to those you want to keep |

You can also remove Unhand in the AI's own settings. That AI then stops using it, but the address stays good for anyone who knows it.

**Did you add your AI by signing in?** iPhone builds up to 261231.1532 could do that. Newer ones can't, so add your AI again, with the address
from the app.

## What is proven

| AI | State |
|---|---|
| [ChatGPT](#chatgpt), web and iPhone app | **real iPhone**: reads, touches, sees screenshots; voice with ChatGPT Voice in the iPhone app |
| [Claude](#claude) app: web, desktop, mobile | **not tried** with this address |
| [Claude Code](#claude-code) 2.1.354 | **pretended phone**: reads, touches, sees screenshots |
| [Codex CLI](#codex-cli) 0.159.0 | **pretended phone**: reads, touches once you allow it, sees screenshots |
| [Antigravity CLI](#antigravity-cli) 1.6.6 | **pretended phone**: reads, touches, sees screenshots through a file it saves on your computer |

- **Real iPhone**: used with the app on an iPhone, with builds before 261231.1846. That one, the first without a sign-in, has not run on a real
  iPhone yet.
- **Pretended phone**: the real AI and its model called our relay, with a program behind it that answers like a phone. It read the screen, pressed
  a button, took a screenshot, and named a number and a shape that were only in the picture.
- **Not tried**: what this page says about it comes from the maker's own pages.

`<address>` below is the address from the Unhand app. The command-line tools save it as plain text in their settings, so never add it to a
project's settings that you share or commit.

## ChatGPT

1. In Unhand on the iPhone, choose ChatGPT and tap **Open chatgpt.com**. It copies the address and opens
   [chatgpt.com/plugins](https://chatgpt.com/plugins) in the browser. To do it on a computer: **?** › **On computer** sends the address and that page
   there. On Android, copy the address and open that page.
2. Choose **Add** (**+**), then **Add custom MCP server**.
3. Name it Unhand, paste the address into **Server URL**, and change **Authentication** from **OAuth** to **No authentication**.
4. Confirm the warning and choose **Create as a plugin**.
5. Install the plugin. The phone doesn't ask you anything.

**A page says "This did not work"?** Then **Authentication** was probably left on **OAuth**, which ChatGPT chooses by itself. Delete Unhand in
ChatGPT (**Plugins** › **Manage** › **Unhand** › **Delete app**, at the bottom), then add it again with **No authentication**. *OAuth or no
authentication*, the third choice there, is not the same.

In a chat, type `@` and pick the plugin. After that it also works in the ChatGPT app on your phone. For voice, set the plugin's permission to
**Allow all tools**: while you talk you can't confirm each step on the screen.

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

For the address, choose **Another AI** in the app and tap **Copy address**.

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

Google's coding agent for the terminal.

```sh
agy mcp add phone <address>
```

Remove it with `agy mcp remove phone`.

Good to know: it does not show a screenshot to the model but saves it as a file on your computer, and the model opens that file. If you
forbid it to read files, it can't see screenshots. The files stay in `~/.gemini/antigravity-cli/brain/`.

## Claude

**From the iPhone app:** choose Claude where you connect an AI. Unhand opens Claude's form with the name and the address filled in.
Read the warning (Anthropic has not checked Unhand), then **Continue**, **Confirm and add** and **Connect**.

**By hand:**

1. Open [claude.ai/plugins](https://claude.ai/plugins).
2. Choose **Add**, then **Add custom connector**.
3. Paste the address into **Server URL**, then **Continue**. The name fills itself in. Then **Add**, and **Connect**.

Either way, in a chat, turn it on with **+** › **Connectors**.

We saw both ways in a browser on 1 and 2 January 2027, the one by hand up to **Add**; what comes after it there was not tried. The line
on the chat is from Anthropic's help. Nobody has tried it with Claude's own app on an iPhone.

Does your page look different? [Anthropic's help page](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp)
still named [claude.ai/customize/connectors](https://claude.ai/customize/connectors) on 2 January 2027. There it is **+ Add** ›
**Add custom connector**, and **No sign-in** where it asks how to sign in.

Good to know:
- **Plans**: all, also Free, which is limited to one custom connector. On Team and Enterprise only an owner can add it; for
  everybody else the menu says "Ask an organization owner".
- **Mobile**: the help page counts the mobile apps among those that use connectors. It doesn't say whether you can add one there, so
  add it in a browser.
- **Voice**: ["Claude can use the tools you've connected"](https://support.claude.com/en/articles/11101966-using-voice-mode) in voice
  mode. The page doesn't mention custom connectors.
- **Your own relay** has to be public, with HTTPS on port 443: Anthropic's servers call it, not your computer.
- Claude asks before it uses a tool; **Allow always** stops the questions for that tool.

## Another AI

It has to support remote MCP servers over *Streamable HTTP*, and take an address without a sign-in. To see screenshots, it has to pass pictures
from tools on to its model. If you got one to work, tell us which version and what you did.
