# axiom-driven-development

A Claude Code plugin marketplace for the Axiom-Driven Development (ADD) methodology.

> **ADD 是方法論，不是一套公理。** 它規定一個 repo 怎麼放自己的公理、怎麼讓 Claude Code 讀到、怎麼讓公理約束開發；公理的內容由使用這套方法的人自己寫。

## 狀態

骨架階段：plugin 還沒有任何 skill。設計在 [#1](https://github.com/PsychQuantAgent/axiom-driven-development/issues/1) 討論，第一個 skill（在 repo 裡建立公理的資料夾層）在 [#2](https://github.com/PsychQuantAgent/axiom-driven-development/issues/2)。

## Plugins

| Plugin | Version | Purpose |
|--------|---------|---------|
| [`axiom-driven-dev`](./plugins/axiom-driven-dev) | 0.1.0 | 骨架，尚無 skill |

## Installation

```bash
claude plugin marketplace add PsychQuantAgent/axiom-driven-development
claude plugin install axiom-driven-dev@axiom-driven-development
```

## 和其他方法的關係

- **IDD**（[issue-driven-development](https://github.com/PsychQuant/issue-driven-development)）管一件工作從 issue 到結案；ADD 管那件工作必須遵守哪些公理。
- **SDD**（Spectra）的 spec 寫一個能力做什麼；ADD 的公理寫無論做哪個能力都必須成立的事。
- **[che-axiom-systems](https://github.com/PsychQuant/che-axiom-systems)** 是一套具體的公理（獨立於開發的領域知識），不是 ADD 的一部分。
