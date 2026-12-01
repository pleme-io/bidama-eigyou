# bidama-eigyou

eigyou (営業): business, a service open for trade — what a running service answers, guards and reports. Its levels: `shisei` (姿勢, posture), `bougyo` (防御, defence), `kyuuji` (給仕, serving), `shihyou` (指標, indicator), `haibi` (配備, deployment), `tsuushin` (通信, communication), `heddaa` (ヘッダー, header), `tajuu` (多重, multiplexing)

eigyou (営業): a blue bidama: business, a service open for trade — what a running service answers, guards and reports. Its levels

## Use

In a project's Bluefile:

```
source("bidama-eigyou", "github:pleme-io/bidama-eigyou", "bidamas")
```

Then run `blue lock .` and load it from a `.b` file:

```
use("eigyou", ...)
```

## Develop

```
nix flake check
BLUE_PATH=bidamas blue test bidamas/eigyou/eigyou.b
```

`nix flake update blue` takes a new blue.

## Regenerate

The locks and the catalogue are generated, never edited:

```
blue lock . bidamas/*/
nix flake lock
nix run .#regen
```

Every other file but `bidamas/` and `heni/` is rendered by repo-forge from this repository's `(defrepo bidama-eigyou ...)` row in pleme-io/repo-forge `repos.lisp`; `repo-forge check --catalog repos.lisp --only bidama-eigyou` says where it drifted.

## History

Split from pleme-io/blue's `bidamas/eigyou` with its history.
