# axiom-driven-development

A Claude Code plugin marketplace for the Axiom-Driven Development (ADD) methodology.

> **ADD 是方法論，不是一套公理。** 它規定一個 repo 怎麼放自己的公理、怎麼讓 Claude Code 讀到、怎麼讓公理約束開發；公理的內容由使用這套方法的人自己寫。

## 怎麼運作

一條公理是一個 `.qmd` 檔，放在 `axioms/`，那是唯一要編輯的地方。其他形式都由它產生：

| 檔案 | 給誰 | 怎麼來 |
|------|------|--------|
| `axioms/A1_….qmd` | 想知道為什麼有這條、怎麼照做的人與 Claude | 自己寫 |
| `axioms/INDEX.md` | 要找公理的人：全部公理、廢止的公理、什麼情況讀哪幾條 | `axioms build` 產生 |
| `.claude/rules/axioms/*.md` | Claude Code，每次自動載入，一條公理一句話 | `axioms build` 產生 |

公理可以直接改，舊句子留在 git。限制只有一個：**不能沒有交代就少管了**。每次修改在 commit 訊息寫明是改述、擴充、限縮還是廢止，少管了哪些例子就點名：

```text
Axiom-Amendment: A2 narrow A2-v2
```

`axioms check` 會找出寫錯的公理、過時的產生檔，以及沒有交代的修改。例子在新條文底下的判定對不對，要由人讀過；工具只列出該讀哪幾個，不會說「沒問題」。

## 安裝

1. 安裝 [pandoc](https://pandoc.org/installing.html) 3.6 以上。有 Quarto 的話可以用它內附的 pandoc，版本要求相同；太舊時 `axioms` 會說明。
2. 用 [Swift](https://www.swift.org/install/) 6.0 以上建置 `axioms`（macOS 與 Linux）：

   ```bash
   git clone https://github.com/axiom-driven-development/axiom-driven-development.git
   cd axiom-driven-development/tools/axioms
   swift build -c release
   mkdir -p ~/.local/bin
   cp .build/release/axioms ~/.local/bin/
   ```

3. 安裝 plugin：

   ```bash
   claude plugin marketplace add axiom-driven-development/axiom-driven-development
   claude plugin install axiom-driven-dev@axiom-driven-development
   ```

目前沒有現成的執行檔可以下載。Windows 沒有測過。

## 使用

在 Claude Code 裡直接說「在這個 repo 建立公理」或「A2 太嚴了，加一個例外」，對應的 skill 是 `axiom-init` 與 `axiom-amend`。不用 Claude Code 也可以自己下指令：

```bash
axioms init                     # 建立空的公理資料夾，裡面的 README 說明每個欄位
axioms build                    # 重新產生索引與規則短檔
axioms check                    # 檢查，適合放進 CI
axioms check --base origin/main # 另外核對這個分支怎麼改了公理，在 PR 上跑
```

`check --base` 要讀得到兩個版本之間的 commit，所以 CI 要抓完整的歷史（GitHub Actions 的 `fetch-depth: 0`）。PR 以 squash 合併時，把 trailer 一起放進合併訊息。

## 目錄

| 位置 | 內容 |
|------|------|
| [`plugins/axiom-driven-dev`](./plugins/axiom-driven-dev) | Claude Code plugin：兩個 skill 與啟動程式 |
| [`tools/axioms`](./tools/axioms) | `axioms` 的原始碼與測試 |
| [`docs/spectra`](./docs/spectra) | 規格 |

設計的討論在 [#1](https://github.com/axiom-driven-development/axiom-driven-development/issues/1) 與 [#2](https://github.com/axiom-driven-development/axiom-driven-development/issues/2)。

## 和其他方法的關係

- **IDD**（[issue-driven-development](https://github.com/PsychQuant/issue-driven-development)）管一件工作從 issue 到結案；ADD 管那件工作必須遵守哪些公理。
- **SDD**（Spectra）的 spec 寫一個能力做什麼；ADD 的公理寫無論做哪個能力都必須成立的事。

## 例子

- **[che-axiom-systems](https://github.com/axiom-driven-development/che-axiom-systems)**：領域知識的公理，例如統計、APA、決策理論。它之於 ADD，就像 mathlib 之於 Lean：是一套公理的內容，不是方法本身。用 ADD 不必安裝它，你也可以建立自己的。它目前用自己的 YAML 與 Markdown 格式，還沒有轉成 ADD 的格式，所以寫法先不要照著做。
