# App Store kit

Everything App Store Connect asks for, ready to paste.

| File | Use |
| --- | --- |
| `names.md` | Three name and subtitle pairs, checked against the store |
| `listing.md` | Promotional text, description, keywords, categories, URLs |
| `review-notes.md` | Notes for App Review: no account, how to try each feature |
| `privacy-answers.md` | App Privacy answers: data not collected, and why that is true |
| `age-rating.md` | Questionnaire answers and the reasoning for 18+ |
| `featuring.md` | Editorial pitch |
| `screenshots/` | iPhone 1320 by 2868, iPad 2064 by 2752, Mac 2880 by 1800 |
| `previews/` | The 25 second videos, iPhone 886 by 1920 and iPad 1200 by 1600. Kept out of git for size |
| `make/` | How the pictures and videos are made |

Support and privacy pages are hosted from the public `lantern-site` repository
at https://rabiats.github.io/lantern-site/.

Build and upload: `scripts/testflight.sh`. Register the phone first with
`scripts/register-device.sh <udid>`.
