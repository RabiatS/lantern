# App Privacy answers for App Store Connect

The whole story is one sentence: Lantern collects no data. These are the
answers to give in App Store Connect, App Privacy.

## Data collection

"Do you or your third-party partners collect data from this app?"
**No, we do not collect data from this app.**

That is the entire questionnaire. Do not select any data type. The nutrition
label will read "Data Not Collected".

## Why that is the truthful answer

- No account, no sign-in, no identifiers generated or stored.
- No analytics, crash reporting, advertising or tracking SDKs
  of any kind. Lantern is built with open source libraries that run on the
  device; none of them sends anything.
- Chats, photos and drawings are stored only on the device and deleted with
  the chat or after seven days. They are never transmitted.
- Speech is turned into text on the device by Apple's SpeechAnalyzer. Audio is
  never written to disk or transmitted.
- If the device lacks Apple's speech model, the system downloads it from Apple
  the first time someone speaks. No audio or text goes with that request.
- The app itself makes one kind of network request: downloading model and voice files
  from huggingface.co over HTTPS, at the user's request. Like any download,
  Hugging Face's servers receive the request; the app sends no identifier,
  no token and no user content with it. Apple's definition of "collected"
  covers data transmitted off the device by the developer or partners in a
  way that can be used; a plain file download does not qualify.
- Benchmark and diagnostic files are written to the app's own Documents
  folder on the device, visible in the Files app, and go nowhere.

## Privacy manifest

`Lantern/PrivacyInfo.xcprivacy` declares: no tracking, no tracking domains,
no collected data types, and three required-reason APIs with their reasons
(UserDefaults CA92.1, file timestamps C617.1, disk space E174.1 and 85F4.1).

## Privacy policy URL

https://rabiats.github.io/lantern-site/privacy
