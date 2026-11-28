# Third-party notices

This file is about software that is **not** written by this project and that travels inside the author's own zips. It is not in this
repository: the repository holds the scripts, tests and documentation, which [LICENSE](LICENSE) covers. The recovery, repartition and
cleaner packages that the flashing procedure uses are listed with their authors in the [README](README.md#credits-and-sources).

## Zstandard (`zstd` 1.5.7)

What it is used for: the author's compressed zip stores every image as a zstd stream, and a static aarch64 `zstd` binary is an entry of that
zip, so that the installer can decompress the images inside TWRP.
The binary is not in this repository.

What is known about the binary that goes into the zip:

| | |
|---|---|
| Project | [facebook/zstd](https://github.com/facebook/zstd), version 1.5.7 |
| Licenses it is offered under | BSD (the file `LICENSE` of the source, reproduced below) or GPL-2.0 (the file `COPYING` of the source), at the choice of the recipient |
| Source it was kept with | `zstd-1.5.7.tar.gz`, `sha256` `eb33e51f49a15e023950cd7825ca74a4a2b43db8354825ac24fc1b7ee09e6fa3`; the same value was checked with `sha256sum -c` against the `.sha256` file stored next to the tarball |
| The binary | static aarch64 ELF, stripped, 1,846,376 B, `sha256` `6148f597718662c654cd8ba8d4237e19c9b598af7242d3d996d067129f4976d1` |
| The license file | `LICENSE` of that source, 1,549 B, `sha256` `7055266497633c9025b777c78eb7235af13922117480ed5c674677adc381c9d8` (printed by the builder; the text below has the same `sha256`) |
| What the binary says about itself | its `.comment` section reads `GCC: (Ubuntu 15.2.0-16ubuntu1) 15.2.0`, and the version string `1.5.7` is inside it |

What is **not** recorded here: the compiler command and the flags the binary was built with, and whether the tarball's own hash is the one that
upstream publishes. (Another build guide lists the same hash for 1.5.7; the upstream release page was not reachable when this was written.)

Where the text travels: the author's builder, from the one that made the v15.1 zip on, puts it at the end of `README.txt` inside the zip, and stops if the license file is missing or does not look like that text. The zip of v15.1 was made that way, and the end of its `README.txt` was compared with the `LICENSE` file. Zips made with the builders before it, such as the v15 zips, do not carry the text.

The text of the BSD license, copied unchanged from the `LICENSE` file of that source tree:

```
BSD License

For Zstandard software

Copyright (c) Meta Platforms, Inc. and affiliates. All rights reserved.

Redistribution and use in source and binary forms, with or without modification,
are permitted provided that the following conditions are met:

 * Redistributions of source code must retain the above copyright notice, this
   list of conditions and the following disclaimer.

 * Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.

 * Neither the name Facebook, nor Meta, nor the names of its contributors may
   be used to endorse or promote products derived from this software without
   specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR
ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON
ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
