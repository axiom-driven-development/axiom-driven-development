# axiom-driven-dev

ADD（Axiom-Driven Development）的 Claude Code plugin。需要 `axioms` 這個工具與 pandoc 3.6 以上。

```text
/plugin install axiom-driven-dev --marketplace axiom-driven-development/axiom-driven-development
```

工具的安裝方式見 [repo 的 README](https://github.com/axiom-driven-development/axiom-driven-development#安裝)。

| 內容 | 用途 |
|------|------|
| `axiom-init` | 在一個 repo 建立公理資料夾，並把你說的公理寫進去。不會自己編公理 |
| `axiom-amend` | 修改或廢止一條公理：逐一核對例子，說明哪些情況不再管，產生 commit 訊息 |
| `bin/axioms` | 啟動已安裝的 `axioms`。版本不符或找不到時說明怎麼建置，不會自己下載 |

變更紀錄見 [`CHANGELOG.md`](./CHANGELOG.md)。
