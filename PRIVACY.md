# Privacy

For Type10 OS based on LineageOS 24.0.

## What the project collects

**Nothing.** Type10 OS has no accounts, no servers that the phone reports to, and no statistics of its own. This page opens only when you tap its link on the phone.

Downloads and issues are on GitHub, which processes data of its visitors under [its own privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement). Issues are public.

## What the phone contacts by itself

Every connection reveals your IP address to the server. This list is based on the source code and settings of the image and has not been verified against network traffic.

| When | Address | Purpose |
|---|---|---|
| Whenever the phone joins a network, and again if a network does not work | `connectivitycheck.gstatic.com`, `www.google.com`; if these fail, also `play.googleapis.com`. The stock software also names `www.google.cn` | Android's check whether the network reaches the internet. Google |
| At intervals | `time.android.com` | Time of day. Google |
| Once a day | `www.gstatic.com` | List that Android uses to check website certificates. Google |
| When the phone determines its position by satellite | `supl.google.com`; `uepodownload.mediatek.com` and `ugepodownload.mediatek.com` | Data that helps find satellites sooner. The request to Google can include nearby mobile cells. Google and MediaTek; sent by the manufacturer's closed-source software |
| Always, with a SIM card | Your mobile operator | Network, calls, texts, voicemail |
| Whenever a server name is looked up | The DNS server of your network, unless you choose one under *Private DNS* | Resolving server names to IP addresses |

With *Location* off in the settings, the location requests should not occur. This has not been verified.

## What contacts others only when you use it or turn it on

| Part | Behaviour |
|---|---|
| Browser | Opens `google.com` as its home page and searches with Google. What you type in the address bar goes to Google for suggestions. All three can be changed in the browser's settings |
| microG, the replacement for Google's services | Device registration, push messages and device attestation are off at first. Turned on, they contact Google; registration then happens once a day, and push messages keep a connection open. Apps that sign in through Google's Firebase, and a Google account that you add, also contact Google. microG says that it removes the IMEI and similar identifiers. [Its list](https://github.com/microg/GmsCore/wiki/Google-Network-Connections) |
| Plektra, the keyboard app | What you type is not sent to a server for predictions. It contacts `pkb.rocks` and GitHub when you open its lists of languages, layouts or versions, or download from them. Voice input through OpenAI or OpenRouter works only if you set it up. [Its privacy policy](https://github.com/pkb-rocks/plektra/blob/v26.12/docs/privacy.md) |
| LineageOS statistics | **Off**, unlike in official LineageOS builds. Turned on, the phone sends to `stats.lineageos.org` once a day: an identifier made from the device's ID, phone model, system version, country, and name and number of the operator. [LineageOS' policy](https://lineageos.org/legal) |
| Number lookup in the phone app | Off. Turned on, it sends numbers or search words to the service you choose |
| Backup | Only to the place you set up |

The system does not check for updates. Apps that you install follow their own policies.

## What is not known

The kernel, the modem and the vendor software stay as Unihertz delivered them, and most of that is closed. What they do is not fully known. The web engine, WebView from LineageOS, has not been examined separately either.

## Contact

Questions and corrections: [issues on GitHub](https://github.com/Type10-OS/titan2elite/issues), which are public. Security problems: [SECURITY.md](SECURITY.md).
