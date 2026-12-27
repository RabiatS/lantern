# KokoroKit

Speaks with Kokoro-82M (hexgrad, Apache 2.0) on MLX. The source is three
packages by mlalma joined into one target:

- `kokoro-ios` 1.0.11 (4d6d1d8), MIT: the voice itself.
- `MisakiSwift` 1.0.6 (6835a1c), Apache 2.0: English spelling to sounds, with
  its dictionaries.
- `MLXUtilsLibrary` 0.0.6 (41f6cfd): one file, `MToken.swift`.

It is a local package because all three pin MLX to 0.30.2, which clashes with
the version Lantern uses and has bugs that turn this voice into static on some
iPhones. Changes from upstream:

- Work is finished in stages and the weights are held at half precision, so a
  nine second sentence peaks at about 0.75 GB instead of 2.3 GB.
- `KokoroWork.betweenSteps` lets the app hold the voice while it is off screen.
- The alignment table is built in one step instead of one per frame.
- The starting phase is uniform noise, as in the original PyTorch code.
- eSpeak (GPL), the voice archive reader, the timers and debug printing are gone.

The voice weights are not here. The app downloads and checks them. The two small
`*_bart.safetensors` files are: they guess how to say words the dictionaries lack.
