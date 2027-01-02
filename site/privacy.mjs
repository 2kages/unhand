// The privacy page, in two languages with the same parts in the same order; the build checks that. Every sentence has to hold for the code that
// is deployed: the relay (relay/src/phone.js, wrangler.toml), the iPhone app (Language.swift, DeveloperImage.swift, Secrets.swift, Shared.swift) and this site.
// "Unhand's own AI": its server, the companies in its choice of models, and what those companies' own terms say. Another model, another text here.
// Don't write that nobody can see the screen: it is not encrypted end to end. Don't write that we follow or are exempt from a law.
import { site } from "./config.mjs";

const policies = { openai: "https://openai.com/policies/privacy-policy/", anthropic: "https://www.anthropic.com/legal/privacy", cloudflare: "https://www.cloudflare.com/privacypolicy/", apple: "https://www.apple.com/legal/privacy/",
  viettel: "https://platform.viettelai.vn/vi/legal/privacy", openrouter: "https://openrouter.ai/privacy", amazon: "https://aws.amazon.com/privacy/" };
/** The private report of the repository: only the maintainers read it. Issues are public. */
const form = `${site.repo}/security/advisories/new`;

export default {
en: {
  path: "/privacy/", lang: "en", other: ["/privacy/vi/", "vi", "Đọc bằng tiếng Việt"],
  title: "Privacy", description: `What ${site.name} sees, who gets it, what we keep, and how you stop it.`,
  h1: "Your data,", mark: "in plain words.", lead: `What ${site.name} sees, who gets it, what we keep, and how you stop it. This page is about the ${site.name} app for iPhone, the server it uses, and this website.`, date: "January 2, 2027",
  dated: "In force since",
  short: ["In short", [
    "<b>Your AI sees your screen while it works.</b> So does the company that makes it. Unhand AI uses several companies, and asks you first.",
    "<b>It passes through our server.</b> That server stores none of it. Only with Unhand AI a second one keeps the talk, locked, for an hour at most.",
    "<b>Your history stays on your iPhone.</b> So does your passcode, if you save it.",
    "<b>You can stop it at any time.</b> One switch in the app, and no AI gets in."]],
  parts: [
    { h2: "What passes through", items: [
      "<b>What is on your screen.</b> As text, and as a picture when your AI takes a screenshot.",
      "<b>What your AI asks for.</b> What it taps and types, which apps and web pages it opens, and why. It can also ask for the names of your apps and for what you copied last.",
      "<b>Why your iPhone can’t be used right now.</b> If your AI asks for something then, it hears the reason: that the iPhone is locked, for example, or that Developer Mode is off.",
      "<b>Your AI may send or buy something without asking you first.</b> We tell every AI to ask before it sends, orders, pays or deletes, but we can’t make sure that it does.",
      `<b>This can be sensitive.</b> Your screen can show your bank, your health, where you are, and private messages. It can also show what other people wrote to you. ${site.name} blocks no app and doesn’t sort anything out. ${site.bank}`],
      fine: `Since build 270101.1349 the app sends the screen only when an AI asks for it. Older ones sent some text to our server without that, so please update. <a href="${site.repo}/blob/main/SECURITY.md#fixed">What it was</a>` },
    { h2: "Who gets it", items: [
      `<b>Our server.</b> It passes everything on between your iPhone and your AI. It runs at Cloudflare, a company in the USA. All of it is encrypted on the way to the server and on the way out, but not end to end: whoever runs the server could change it to look inside, and so could Cloudflare. Our code doesn’t.`,
      `<b>The company that makes your AI.</b> You choose it. For ChatGPT it is OpenAI, for Claude it is Anthropic. What it keeps, for how long, and what it does with it is up to its own rules, not ours: <a href="${policies.openai}">OpenAI</a>, <a href="${policies.anthropic}">Anthropic</a>.`,
      `<b>Anyone who has your key.</b> The key in the app is a web address that leads to your iPhone; older versions call it your address. Whoever has it can see and use your iPhone while ${site.name} is on. If you give it to another AI, the company behind that one gets your screen, too. Keep it like a password.`,
      "<b>Nobody else gets it from us,</b> unless you use Unhand AI. That has its own part below. We don’t sell your data, and we show no ads."],
      fine: "These companies may work with your data outside your country." },
    { h2: "What our server keeps", items: [
      "<b>Two fingerprints.</b> One of your key, and one of a second key with which your iPhone proves itself. A fingerprint (SHA-256) is enough to check a key, but the key can’t be read from it.",
      "<b>The kind of phone,</b> iPhone or Android, and <b>whether you switched it off.</b>",
      "<b>Nothing of your screen, and nothing your AI did.</b> No name, no e-mail, no internet address. Our server writes no logs."],
      fine: `These few lines stand under your iPhone’s random number, which is the first part of your key. They have no end date: they stay until we delete them, and for 30 days after that they could still be brought back at Cloudflare. Cloudflare sees internet addresses, as with every web request. What it keeps stands in <a href="${policies.cloudflare}">its own rules</a>.` },
    { h2: "If you use Unhand AI", items: [
      "<b>Only if you want it.</b> It isn’t open to everyone yet. You sign in, the app names the companies that get something, and nothing goes to them before you agree. If you use ChatGPT or Claude instead, this part is not about you.",
      "<b>Signing in.</b> Apple, later also Google, confirms to our second server who you are. With a secret key the server turns that into a number, and keeps the number, not your name.",
      "<b>Your e-mail address.</b> If Apple or Google sends it along, the server keeps a fingerprint of it, made with our secret key, and whether it is one of Apple’s “Hide My Email” addresses. That tells whether you are invited. Unless you ask to join, the address itself is not kept. Only if you gave it to us for an invitation does it stand on our list of guests, which lies encrypted at Cloudflare, and on our own computer.",
      "<b>If you ask to join.</b> While Unhand AI is open to a few only, you sign in to ask for a place. Our server then puts the number of your account on a waiting list at Cloudflare, with your e-mail address if Apple or Google gives it to us. The address is encrypted with a key of ours. We use it only to choose whom to let in, and we send you no mail. It is deleted when you are let in, when you delete your account, or after 180 days. Once you are in, only a mark at your number stays, until you delete your account.",
      "<b>What goes out during a task.</b> What you ask for, the words on your screen, and sometimes a picture of it. We don’t tell the companies who you are, but your screen can show it.",
      `<b>Viettel, in Vietnam,</b> plans each step. It gets your words, the words on your screen, and what a picture shows, written down. Its general rules name the training of AI as one of the uses of data, and give no day on which data is deleted. <a href="${policies.viettel}">Viettel’s rules</a>`,
      `<b>OpenRouter, in the USA,</b> gets the pictures and passes them on to Amazon. There, Claude Haiku reads them. Anthropic made that model, but doesn’t get the pictures. We ask that the pictures aren’t routinely stored. <a href="${policies.openrouter}">OpenRouter</a>, <a href="${policies.amazon}">Amazon</a>`,
      "<b>What was said and seen</b> stays on our server for an hour at most after the last step, and it is locked. The key comes from your iPhone. The server has it in its memory while it needs it, and never stores it. On your iPhone the talk stays until the next one begins, or until you sign out.",
      "<b>What else our server keeps.</b> Your number, when you agreed to which company, fingerprints of your last five sign-ins, a mark of your last message so that it doesn’t run twice, and how many tasks you had today.",
      "<b>Speaking instead of typing.</b> Your iPhone turns your voice into words and reads the answer out loud, all by itself. The sound never leaves it. The words it hears go to the AI, like typed ones. For that it downloads some files once. After you agreed to Unhand AI, the download begins by itself when you open that AI on Wi-Fi. On mobile data the app asks first. They come from Hugging Face, which sees your internet address.",
      "<b>The microphone.</b> While you talk, it stays on, in other apps and with the screen off too. Tap “Mic off” or say “end” to stop it. After 2 minutes of silence it turns off by itself, unless a task is running, and after 15 minutes in any case.",
      "<b>Always allow.</b> If you choose it, Unhand AI sends messages in that app without asking again. Before it pays, orders or deletes, it still asks. It knows buttons by their words, so it may miss one. The list of these apps is kept on your iPhone. During a task it goes along to our server, and is gone with the talk. <b>To take it back:</b> the person at the top right of the Unhand AI tab › Always allow.",
      "<b>To stop it:</b> the person at the top right of the Unhand AI tab › Withdraw consent. A running task ends at once. <b>To delete it:</b> Delete account, in the same place. Then the voice files go from your iPhone, and all of it goes from our server, except today’s count of tasks, which goes at midnight (UTC)."],
      fine: "For 30 days, what was deleted could still be brought back at Cloudflare, where this server runs, too. What was said and seen stays locked even then." },
    { h2: "What stays on your iPhone", items: [
      "<b>The history.</b> Every step your AI did, with screenshots. The screenshots are deleted after 24 hours, or after the time you choose, from 1 hour to 90 days. If Unhand isn’t running then, they go the next time it is. The steps stay until you delete them. <b>To delete it:</b> History › … › Delete all. Or swipe one conversation to the left.",
      "<b>Your passcode,</b> only if you save it. It is in the iPhone’s Keychain, and neither our server nor your AI gets it. <b>To delete it:</b> Settings › AI while locked › Delete passcode.",
      "<b>Your key, and a second one that proves this is your iPhone.</b> They are in the Keychain, too, and so is what you agreed to, and when. For Claude, a link carries the key to its form. Safari may keep that link in its history. <b>To make the old ones useless:</b> Settings › Change key.",
      "<b>Which AIs have connected.</b> The name of each, when it first did, and the number in Unhand’s name there, such as “Unhand 2”. This is in the Keychain, too. Deleting the history doesn’t remove it; changing the key does.",
      "<b>Notifications,</b> only if you allow them. Your iPhone makes them itself, without a server of ours. They tell you when it is your turn, when you have to sign in, when Unhand has stopped, when an AI is connected, after its first task, and when AI can’t use your iPhone any more. Most of them name the AI. When Unhand AI is done, the notification shows the beginning of its answer.",
      "<b>Whether ChatGPT or Claude is on your iPhone.</b> The app looks when you choose your AI. It doesn’t store the answer, and sends it to nobody."],
      fine: "None of this goes into a backup. Only your settings in the app can: how far you got with the setup, for example, and which AI you chose. If you delete the app, the history is gone, but iOS keeps what is in the Keychain. So delete the passcode and change the key first. If you use Unhand AI, sign out there, too." },
    { h2: "When you set it up", items: [
      `<b>One question for the country.</b> The app asks once which country your iPhone’s internet address is in: to start in Vietnamese or English, and to know whether to ask for your yes before an AI sees your screen. It does that in Vietnam. Cloudflare answers, and our own code never sees the question. It carries your internet address, as every web request does, but no name, no key and no language.`,
      "<b>Apple’s tools.</b> The app downloads a file from GitHub, or from jsDelivr if that fails. They see your internet address. Then it asks Apple to sign the file for your iPhone. For that, Apple gets the number of your iPhone’s chip. This can happen again later, for example after your iPhone has restarted.",
      `<b>TestFlight.</b> You get the beta through Apple’s TestFlight. Apple collects crash reports and how the beta is used, and passes them on to us, with any feedback you send. <a href="${policies.apple}">Apple’s rules</a>`] },
    { h2: "When Unhand connects your AI for you", items: [
      "<b>Only after you say yes, each time.</b> Unhand taps through a few set steps. No AI does this.",
      "<b>It looks whether you are signed in.</b> It opens the ChatGPT or Claude app, if you have one, and that AI’s page in Safari. The app may open on your last chat. Unhand only looks for the sign-in page there. While you sign in, it only watches whether you are through.",
      "<b>It looks whether Unhand is there already.</b> It reads the list of plugins at ChatGPT or Claude and compares the key. If Unhand isn’t there, it fills in the form.",
      "<b>ChatGPT or Claude gets the name Unhand and your key.</b> What Unhand reads on these pages isn’t sent to us and isn’t kept. Your history only says how it ended.",
      "<b>It uses your clipboard for a moment</b> to fill in the form. Then it puts back the text you had copied.",
      "<b>While Unhand is connecting, no AI can see these pages.</b> To stop it, open Unhand. If it stops halfway, or if your part takes longer than 10 minutes, the form with your key may stay open. An AI that is connected to your iPhone could then see it. Closing that page is enough."] },
    { h2: "This website", items: [
      "<b>No cookies, no trackers, no forms.</b> Cloudflare delivers the pages and sees your internet address for that."] },
    { h2: "Your rights", items: [
      "<b>Take back your yes.</b> If the app asked you whether an AI may see your screen: Settings › About › Your data › Withdraw. That changes the key and cuts off every AI. Everywhere: turn off “Let AI use this iPhone” in the app, and it stops at once. Change the key, and every AI that had it is out. You can also remove Unhand in your AI’s settings.",
      "<b>See your data.</b> Your history is in the app. If you want to know what our server keeps for your iPhone, or want a copy, write to us.",
      "<b>Correct it.</b> Change the key, and the new fingerprint takes the place of the old one. If anything else is wrong, write to us.",
      "<b>Delete it.</b> On your iPhone you do it yourself, as shown above. For what our server keeps, write to us. We’ll ask you to tap “Change key” in the app, so that we can see it is yours, and then to delete the app or leave it off: an iPhone that connects again gets a new entry. What your AI’s company has, only that company can delete, so ask it, too.",
      "<b>Limit it, or say no.</b> Use Unhand only when you want to, and keep it off for the rest. Or write to us.",
      "<b>Complain.</b> Tell us first, if you like. You can always go to the authority for data protection in your country. In Vietnam it is the one under the Ministry of Public Security."],
      table: [["What you ask for", "Done within", "If another company has to help"], ["See, correct or copy", "10 days", "15 days"], ["Stop, limit or say no", "15 days", "20 days"], ["Delete", "20 days", "30 days"]],
      fine: "We answer within 2 working days. If something takes longer than in this table, we tell you why." },
    { h2: "How to reach us", items: [
      `<b>Write to us on GitHub,</b> with the <a href="${form}">private form</a>. Only the people who make ${site.name} can read it. You need a free GitHub account. The form is made for security problems, so just put “Privacy” in the title.`,
      "<b>Don’t send us your whole key.</b> The first 10 characters behind “/mcp/” are enough to find your entry, and alone they open nothing.",
      `<b>Not about your own data?</b> Then ask <a href="${site.repo}/issues">in public</a>, where everybody can read along.`] },
    { h2: "When this page changes", items: [
      "<b>The date at the top changes with it.</b> If it changes what happens with your data, we also say so in the notes of the next beta, before it applies.",
      `<b>Every earlier version</b> is <a href="${site.repo}/commits/main/site/privacy.mjs">on GitHub</a>.`] },
  ],
},
vi: {
  path: "/privacy/vi/", lang: "vi", other: ["/privacy/", "en", "Read it in English"],
  title: "Quyền riêng tư", description: `${site.name} thấy gì, ai nhận được, chúng tôi giữ gì, và bạn dừng lại thế nào.`,
  h1: "Dữ liệu của bạn,", mark: "nói cho dễ hiểu.", lead: `${site.name} thấy gì, ai nhận được, chúng tôi giữ gì, và bạn dừng lại thế nào. Trang này nói về ứng dụng ${site.name} cho iPhone, máy chủ của nó và trang web này.`, date: "2/1/2027",
  dated: "Áp dụng từ",
  short: ["Tóm tắt", [
    "<b>AI thấy màn hình của bạn khi nó làm việc.</b> Công ty làm ra AI đó cũng vậy. Unhand AI dùng nhiều công ty, và hỏi bạn trước.",
    "<b>Nội dung đi qua máy chủ của chúng tôi.</b> Máy chủ đó không lưu lại. Chỉ với Unhand AI, một máy chủ thứ hai giữ cuộc nói chuyện, có khoá, tối đa một giờ.",
    "<b>Lịch sử chỉ nằm trên iPhone của bạn.</b> Mật mã cũng vậy, nếu bạn có lưu.",
    "<b>Bạn dừng lúc nào cũng được.</b> Tắt một công tắc trong ứng dụng là không AI nào vào được."]],
  parts: [
    { h2: "Những gì đi qua", items: [
      "<b>Những gì có trên màn hình.</b> Dưới dạng chữ, và dưới dạng ảnh khi AI chụp màn hình.",
      "<b>Những gì AI yêu cầu.</b> Nó bấm gì, gõ gì, mở ứng dụng và trang web nào, và để làm gì. Nó cũng có thể hỏi tên các ứng dụng trong máy và nội dung bạn vừa sao chép.",
      "<b>Vì sao lúc này chưa dùng được iPhone.</b> Nếu khi đó AI của bạn yêu cầu gì, nó được báo lý do: chẳng hạn iPhone đang khoá, hoặc Chế độ nhà phát triển đang tắt.",
      "<b>AI có thể gửi hoặc mua mà không hỏi bạn trước.</b> Chúng tôi dặn mọi AI phải hỏi trước khi gửi, đặt hàng, trả tiền hay xoá, nhưng không thể bảo đảm là nó làm theo.",
      `<b>Trong đó có thể có thông tin nhạy cảm.</b> Màn hình có thể hiện ngân hàng, sức khoẻ, nơi bạn đang ở và tin nhắn riêng. Nó cũng có thể hiện những gì người khác viết cho bạn. ${site.name} không chặn ứng dụng nào và không lọc bớt gì. Hãy tắt ${site.name} trước khi mở ngân hàng hay bất cứ thứ gì có mã, và đóng ứng dụng đó trước khi bật lại.`],
      fine: `Từ bản 270101.1349, ứng dụng chỉ gửi màn hình đi khi có AI yêu cầu. Các bản cũ hơn có gửi một ít chữ tới máy chủ dù không AI nào hỏi, nên bạn hãy cập nhật. <a href="${site.repo}/blob/main/SECURITY.md#fixed">Đó là gì (tiếng Anh)</a>` },
    { h2: "Ai nhận được", items: [
      `<b>Máy chủ của chúng tôi.</b> Nó chuyển mọi thứ qua lại giữa iPhone và AI của bạn. Nó chạy trên Cloudflare, một công ty ở Mỹ. Mọi thứ được mã hoá trên đường tới máy chủ và trên đường đi ra, nhưng không mã hoá đầu cuối: người vận hành máy chủ có thể sửa nó để xem bên trong, Cloudflare cũng vậy. Mã của chúng tôi không làm thế.`,
      `<b>Công ty làm ra AI của bạn.</b> Bạn là người chọn. Với ChatGPT là OpenAI, với Claude là Anthropic. Họ giữ gì, giữ bao lâu và dùng làm gì là theo quy định của họ, không phải của chúng tôi: <a href="${policies.openai}">OpenAI</a>, <a href="${policies.anthropic}">Anthropic</a>.`,
      `<b>Bất cứ ai có chìa khoá của bạn.</b> Chìa khoá trong ứng dụng là một địa chỉ web dẫn tới iPhone của bạn; các bản cũ gọi nó là địa chỉ. Ai có nó đều xem và dùng được iPhone của bạn khi ${site.name} đang bật. Nếu bạn đưa nó cho một AI khác, công ty làm ra AI đó cũng nhận được màn hình của bạn. Hãy giữ kín như mật khẩu.`,
      "<b>Ngoài ra, chúng tôi không đưa cho ai,</b> trừ khi bạn dùng Unhand AI. AI đó có phần riêng ở dưới. Chúng tôi không bán dữ liệu của bạn và không có quảng cáo."],
      fine: "Các công ty này có thể xử lý dữ liệu của bạn ở ngoài nước bạn." },
    { h2: "Máy chủ của chúng tôi giữ gì", items: [
      "<b>Hai dấu vân tay của khoá.</b> Một của chìa khoá của bạn, một của khoá thứ hai mà iPhone dùng để chứng minh đó là nó. Dấu vân tay (SHA-256) đủ để kiểm tra khoá, nhưng không đọc ngược ra khoá được.",
      "<b>Loại máy,</b> iPhone hay Android, và <b>bạn có đang tắt hay không.</b>",
      "<b>Không giữ gì của màn hình, cũng không giữ việc AI đã làm.</b> Không tên, không e-mail, không địa chỉ mạng. Máy chủ của chúng tôi không ghi nhật ký."],
      fine: `Mấy dòng này nằm dưới một mã số ngẫu nhiên của iPhone, là phần đầu trong chìa khoá của bạn. Chúng không có ngày hết hạn: chúng còn đó tới khi chúng tôi xoá, và trong 30 ngày sau đó vẫn có thể khôi phục được ở Cloudflare. Cloudflare thấy địa chỉ mạng, như với mọi lượt truy cập web. Họ giữ gì thì xem <a href="${policies.cloudflare}">quy định của họ</a>.` },
    { h2: "Nếu bạn dùng Unhand AI", items: [
      "<b>Chỉ khi bạn muốn.</b> AI này chưa mở cho mọi người. Bạn đăng nhập, ứng dụng nêu tên các công ty sẽ nhận dữ liệu, và không gì được gửi cho họ trước khi bạn đồng ý. Nếu bạn dùng ChatGPT hay Claude thì phần này không nói về bạn.",
      "<b>Đăng nhập.</b> Apple, sau này cả Google, xác nhận với máy chủ thứ hai của chúng tôi bạn là ai. Máy chủ dùng một khoá bí mật để biến điều đó thành một con số, và giữ con số, không giữ tên bạn.",
      "<b>Địa chỉ e-mail của bạn.</b> Nếu Apple hoặc Google gửi kèm, máy chủ giữ một dấu vân tay của nó, làm bằng khoá bí mật của chúng tôi, và việc đó có phải địa chỉ “Ẩn email của tôi” của Apple hay không. Nhờ vậy máy chủ biết bạn có được mời không. Nếu bạn không xin dùng thử thì bản thân địa chỉ không được giữ. Chỉ khi bạn đưa nó cho chúng tôi để được mời thì nó mới nằm trong danh sách khách, được mã hoá ở Cloudflare, và trên máy tính của chúng tôi.",
      "<b>Nếu bạn xin dùng thử.</b> Khi Unhand AI mới mở cho một số người, bạn đăng nhập để xin dùng thử. Khi đó máy chủ của chúng tôi ghi mã số tài khoản của bạn vào một danh sách chờ ở Cloudflare, kèm địa chỉ e-mail nếu Apple hoặc Google gửi cho chúng tôi. Địa chỉ được mã hoá bằng khoá của chúng tôi. Chúng tôi chỉ dùng nó để chọn ai được mở, và không gửi thư cho bạn. Địa chỉ bị xoá khi bạn được mở, khi bạn xoá tài khoản, hoặc sau 180 ngày. Khi bạn được mở, chỉ còn một dấu ở mã số của bạn, tới khi bạn xoá tài khoản.",
      "<b>Những gì được gửi đi khi làm việc.</b> Điều bạn nhờ, chữ trên màn hình, và đôi khi cả ảnh màn hình. Chúng tôi không nói cho các công ty biết bạn là ai, nhưng màn hình của bạn có thể cho thấy điều đó.",
      `<b>Viettel, ở Việt Nam,</b> nghĩ từng bước. Họ nhận lời của bạn, chữ trên màn hình, và phần mô tả bằng chữ của ảnh. Quy định chung của họ có ghi huấn luyện AI là một trong các mục đích dùng dữ liệu, và không ghi ngày nào sẽ xoá. <a href="${policies.viettel}">Quy định của Viettel</a>`,
      `<b>OpenRouter, ở Mỹ,</b> nhận ảnh rồi chuyển cho Amazon. Ở đó, Claude Haiku đọc ảnh. Anthropic làm ra AI này nhưng không nhận ảnh. Chúng tôi yêu cầu ảnh không bị lưu lại theo lệ thường. <a href="${policies.openrouter}">OpenRouter</a>, <a href="${policies.amazon}">Amazon</a>`,
      "<b>Những gì đã nói và đã thấy</b> nằm trên máy chủ của chúng tôi tối đa một giờ sau bước cuối cùng, và được khoá lại. Chìa khoá đến từ iPhone của bạn. Máy chủ chỉ có nó trong bộ nhớ khi cần, và không bao giờ lưu nó. Trên iPhone, cuộc nói chuyện còn đó tới khi có cuộc mới, hoặc tới khi bạn đăng xuất.",
      "<b>Máy chủ còn giữ gì nữa.</b> Con số của bạn, bạn đồng ý với công ty nào vào lúc nào, dấu vân tay của năm lần đăng nhập gần nhất, một dấu của tin nhắn cuối để nó không chạy hai lần, và số việc hôm nay của bạn.",
      "<b>Nói thay vì gõ.</b> iPhone tự biến giọng nói của bạn thành chữ và tự đọc câu trả lời. Tiếng nói không rời khỏi máy. Lời nghe được thì gửi cho AI, như chữ bạn gõ. Để làm được vậy, iPhone tải về một lần các tệp cần thiết. Bạn đã đồng ý dùng Unhand AI thì khi có Wi-Fi, bạn mở AI này là máy tự tải. Nếu dùng mạng di động, ứng dụng hỏi bạn trước. Các tệp đó đến từ Hugging Face. Họ thấy địa chỉ mạng của bạn.",
      "<b>Micrô.</b> Khi nói chuyện, micrô bật cả lúc bạn mở ứng dụng khác hay tắt màn hình. Bấm “Tắt micrô” hoặc nói “kết thúc” là tắt. Im lặng 2 phút thì tự tắt, trừ khi đang làm dở việc. Lâu nhất là 15 phút.",
      "<b>Luôn cho phép.</b> Nếu bạn chọn, Unhand AI gửi tin nhắn trong ứng dụng đó mà không hỏi lại. Trước khi trả tiền, đặt hàng hay xoá, nó vẫn hỏi. Nó nhận ra nút nhờ chữ trên nút, nên có thể bỏ sót. Danh sách các ứng dụng này nằm trên iPhone của bạn. Khi làm việc, nó được gửi kèm tới máy chủ của chúng tôi, và mất cùng cuộc nói chuyện. <b>Cách rút lại:</b> bấm hình người ở góc trên bên phải của tab Unhand AI › Luôn cho phép.",
      "<b>Cách dừng:</b> bấm hình người ở góc trên bên phải của tab Unhand AI › Rút đồng ý. Việc đang chạy dừng ngay. <b>Cách xoá:</b> bấm Xoá tài khoản, cũng ở đó. Khi đó các tệp giọng nói trên iPhone bị xoá, và mọi thứ trên máy chủ của chúng tôi mất hết, trừ số việc hôm nay, mất lúc nửa đêm theo giờ UTC (7 giờ sáng ở Việt Nam)."],
      fine: "Trong 30 ngày, những gì đã xoá vẫn có thể khôi phục được ở Cloudflare, nơi máy chủ này cũng chạy. Những gì đã nói và đã thấy thì ngay cả khi đó vẫn bị khoá." },
    { h2: "Những gì chỉ nằm trên iPhone", items: [
      "<b>Lịch sử.</b> Mọi bước AI đã làm, kèm ảnh màn hình. Ảnh bị xoá sau 24 giờ, hoặc sau thời gian bạn chọn, từ 1 giờ tới 90 ngày. Nếu lúc đó Unhand không chạy thì ảnh bị xoá ở lần chạy sau. Các bước thì còn tới khi bạn xoá. <b>Cách xoá:</b> Lịch sử › … › Xoá hết. Hoặc vuốt một cuộc trò chuyện sang trái.",
      "<b>Mật mã của bạn,</b> chỉ khi bạn lưu. Nó nằm trong Keychain của iPhone; máy chủ và AI không nhận được. <b>Cách xoá:</b> Cài đặt › AI dùng khi máy khoá › Xoá mật mã.",
      "<b>Chìa khoá của bạn, và một khoá thứ hai để chứng minh đây là iPhone của bạn.</b> Cũng nằm trong Keychain, cùng với những gì bạn đã đồng ý và ngày đồng ý. Với Claude, chìa khoá nằm trong link mở mẫu. Safari có thể giữ link đó trong lịch sử duyệt web. <b>Cách làm cho chìa khoá cũ hết dùng được:</b> Cài đặt › Đổi chìa khoá.",
      "<b>Những AI đã kết nối.</b> Tên từng AI, lần đầu nó kết nối, và số trong tên của Unhand ở đó, chẳng hạn “Unhand 2”. Phần này cũng nằm trong Keychain. Xoá lịch sử thì nó vẫn còn; đổi chìa khoá thì mất.",
      "<b>Thông báo,</b> chỉ khi bạn cho phép. iPhone tự tạo ra chúng, không qua máy chủ nào của chúng tôi. Chúng báo khi tới lượt bạn, khi bạn cần đăng nhập, khi Unhand đã dừng, khi đã nối xong một AI, sau việc đầu tiên của AI đó, và khi AI không dùng được iPhone nữa. Phần lớn có tên AI. Khi Unhand AI làm xong, thông báo hiện phần đầu câu trả lời.",
      "<b>Máy có ChatGPT hay Claude không.</b> Ứng dụng xem điều đó khi bạn chọn AI. Nó không lưu câu trả lời và không gửi cho ai."],
      fine: "Không thứ nào trong số này vào bản sao lưu. Chỉ các cài đặt của bạn trong ứng dụng thì có thể, chẳng hạn bạn đã cài tới bước nào và đã chọn AI nào. Nếu bạn xoá ứng dụng thì lịch sử mất, nhưng iOS vẫn giữ những gì trong Keychain. Vì vậy hãy xoá mật mã và đổi chìa khoá trước. Nếu bạn dùng Unhand AI thì hãy đăng xuất nữa." },
    { h2: "Khi bạn cài đặt", items: [
      `<b>Một câu hỏi về quốc gia.</b> Ứng dụng hỏi một lần xem iPhone đang ở nước nào, dựa vào địa chỉ mạng. Nhờ vậy nó biết nên bắt đầu bằng tiếng Việt hay tiếng Anh, và có cần hỏi bạn trước khi cho AI thấy màn hình không. Ở Việt Nam, ứng dụng có hỏi. Cloudflare trả lời, mã của chúng tôi không thấy câu hỏi đó. Câu hỏi mang theo địa chỉ mạng của bạn, như mọi lượt truy cập web, nhưng không có tên, không có khoá và không có ngôn ngữ.`,
      "<b>Công cụ của Apple.</b> Ứng dụng tải một tệp từ GitHub, hoặc từ jsDelivr nếu không được. Họ thấy địa chỉ mạng của bạn. Sau đó ứng dụng nhờ Apple ký tệp đó cho iPhone của bạn. Để làm việc này, Apple nhận số của con chip trong iPhone. Việc này có thể lặp lại về sau, chẳng hạn sau khi iPhone khởi động lại.",
      `<b>TestFlight.</b> Bạn nhận bản thử qua TestFlight của Apple. Apple thu thập báo cáo lỗi và cách bản thử được dùng, rồi chuyển cho chúng tôi, cùng với góp ý bạn gửi. <a href="${policies.apple}">Quy định của Apple</a>`] },
    { h2: "Khi Unhand nối AI giúp bạn", items: [
      "<b>Chỉ sau khi bạn đồng ý, mỗi lần một lượt.</b> Unhand tự bấm theo các bước có sẵn. Không AI nào làm việc này.",
      "<b>Nó xem bạn đã đăng nhập chưa.</b> Nó mở ứng dụng ChatGPT hoặc Claude nếu máy có, và trang của AI đó trong Safari. Ứng dụng có thể mở ra đoạn chat gần nhất. Ở đó Unhand chỉ tìm trang đăng nhập. Khi bạn đăng nhập, nó chỉ xem bạn đã xong chưa.",
      "<b>Nó xem đã có Unhand ở đó chưa.</b> Nó đọc danh sách plugin ở ChatGPT hoặc Claude và so chìa khoá. Nếu chưa có Unhand, nó điền mẫu giúp bạn.",
      "<b>ChatGPT hoặc Claude nhận tên Unhand và chìa khoá của bạn.</b> Những gì Unhand đọc trên các trang này không gửi cho chúng tôi và không được giữ lại. Lịch sử chỉ ghi kết quả.",
      "<b>Nó dùng bộ nhớ tạm của bạn trong chốc lát</b> để điền mẫu. Sau đó nó trả lại đoạn chữ bạn đã sao chép.",
      "<b>Trong lúc Unhand đang nối, không AI nào xem được các trang này.</b> Muốn dừng, mở Unhand. Nếu việc nối dừng giữa chừng, hoặc phần của bạn lâu hơn 10 phút, mẫu có chìa khoá của bạn có thể vẫn mở. Khi đó, AI đã nối với iPhone có thể thấy nó. Bạn chỉ cần đóng trang đó lại."] },
    { h2: "Trang web này", items: [
      "<b>Không cookie, không theo dõi, không biểu mẫu.</b> Cloudflare đưa các trang tới bạn và vì thế thấy địa chỉ mạng của bạn."] },
    { h2: "Quyền của bạn", items: [
      "<b>Rút lại sự đồng ý.</b> Nếu ứng dụng đã hỏi bạn có cho AI thấy màn hình không: Cài đặt › Giới thiệu › Dữ liệu của bạn › Rút lại. Chìa khoá sẽ đổi và mọi AI bị ngắt. Ở đâu cũng vậy: tắt “Cho AI dùng iPhone” trong ứng dụng là dừng ngay. Đổi chìa khoá thì mọi AI có chìa khoá cũ đều bị ngắt. Bạn cũng có thể gỡ Unhand trong phần cài đặt của AI.",
      "<b>Xem dữ liệu.</b> Lịch sử nằm trong ứng dụng. Muốn biết máy chủ giữ gì cho iPhone của bạn, hoặc muốn có một bản, hãy viết cho chúng tôi.",
      "<b>Sửa.</b> Đổi chìa khoá thì dấu vân tay mới thay dấu cũ. Nếu có gì khác bị sai, hãy viết cho chúng tôi.",
      "<b>Xoá.</b> Trên iPhone thì bạn tự xoá, như đã chỉ ở trên. Phần máy chủ giữ thì hãy viết cho chúng tôi. Chúng tôi sẽ nhờ bạn bấm “Đổi chìa khoá” trong ứng dụng để thấy đó đúng là của bạn, rồi xoá ứng dụng hoặc cứ để tắt: iPhone nào kết nối lại sẽ có một mục mới. Phần công ty làm ra AI đang có thì chỉ họ xoá được, nên bạn hãy yêu cầu cả họ.",
      "<b>Hạn chế hoặc phản đối.</b> Chỉ bật Unhand khi bạn muốn, còn lại cứ tắt. Hoặc viết cho chúng tôi.",
      "<b>Khiếu nại.</b> Bạn có thể nói với chúng tôi trước. Lúc nào bạn cũng có quyền tới cơ quan bảo vệ dữ liệu cá nhân của nước mình. Ở Việt Nam, đó là cơ quan chuyên trách thuộc Bộ Công an."],
      table: [["Bạn yêu cầu", "Xong trong", "Nếu cần công ty khác cùng làm"], ["Xem, sửa hoặc lấy một bản", "10 ngày", "15 ngày"], ["Dừng, hạn chế hoặc phản đối", "15 ngày", "20 ngày"], ["Xoá", "20 ngày", "30 ngày"]],
      fine: "Chúng tôi trả lời trong 2 ngày làm việc. Nếu việc gì lâu hơn trong bảng này, chúng tôi cho bạn biết lý do." },
    { h2: "Cách liên hệ", items: [
      `<b>Viết cho chúng tôi trên GitHub,</b> bằng <a href="${form}">mẫu thư riêng</a>. Chỉ những người làm ra ${site.name} đọc được. Bạn cần một tài khoản GitHub miễn phí. Mẫu này vốn để báo lỗi bảo mật, nên bạn chỉ cần ghi “Privacy” ở tiêu đề.`,
      "<b>Đừng gửi cả chìa khoá cho chúng tôi.</b> Chỉ cần 10 ký tự đầu sau “/mcp/” là tìm ra phần của bạn, và chỉ chừng đó thì không mở được gì.",
      `<b>Không phải chuyện dữ liệu riêng của bạn?</b> Vậy hãy hỏi <a href="${site.repo}/issues">công khai</a>, ai cũng đọc được.`] },
    { h2: "Khi trang này thay đổi", items: [
      "<b>Ngày ở đầu trang đổi theo.</b> Nếu thay đổi đó ảnh hưởng tới dữ liệu của bạn, chúng tôi cũng báo trong ghi chú của bản thử kế tiếp, trước khi áp dụng.",
      `<b>Mọi phiên bản trước</b> đều có <a href="${site.repo}/commits/main/site/privacy.mjs">trên GitHub</a>.`] },
  ],
},
};
