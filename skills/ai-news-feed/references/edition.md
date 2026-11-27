# Edition JSON

Input for `scripts/builddigest.go`. One file per edition.

```
go run /path/to/skills/ai-news-feed/scripts/*.go \
  -data edition.json \
  -css  /path/to/skills/ai-news-feed/references/digest.css \
  -out  digest
```

Output: `digest/index.html`, `digest/items/<slug>.html`, `digest/digest.css`.
Open `digest/index.html`. A full worked example is in `edition.example.json`.

## Top level

| Field | Meaning |
|---|---|
| `range` | Date range shown in the masthead, e.g. `"24 – 27 November 2026"` |
| `compiled` | Date the edition was built, shown in the top bar |
| `notCovered` | One line naming sources that could not be checked. Omit or leave empty to drop the footer |
| `lead` | Slug of the lead story (highest score) |
| `tops` | Slugs of the remaining top stories, up to 4, highest score first |
| `themes` | `[{ "name": ..., "items": [slug, ...] }]`. Skip empty themes. The builder balances them across two columns |
| `papers` | Slugs of papers, 3 max. Omit to drop the section |
| `items` | Every item, in any order. Slugs must be unique and every slug referenced above must exist |

## Item

| Field | Meaning |
|---|---|
| `slug` | Filename for the item page. Lowercase, hyphenated |
| `title`, `org`, `date` | Headline, source name, publication date as shown on the source |
| `by` | Author(s), if the source names them. Optional |
| `url` | The original article. Linked from the index and the item page |
| `img` | The source page's own `og:image` / `twitter:image`. Never invent one; leave empty for a text-only item |
| `imgAlt`, `caption` | Alt text; caption only when the image comes from a different page than `url`, e.g. `"Image: Understanding AI"` |
| `theme` | Short label in the kicker. Optional |
| `dek` | One or two sentences on the index |
| `standfirst` | Italic line under the headline on the item page |
| `body` | Paragraphs of the summary, 2–4, 150–250 words total. Paraphrase; report claims as claims |
| `points` | 3–4 bullets under "In short" |
| `further` | `[{title, url, note}]` under "Further reading" |
| `commentary` | `[{title, url}]` shown under the dek on the index, for takes on the same story |

## Rules

- Reader-facing copy only. Keep window defaults, "outside source list" tags and fetch caveats out of the page; put them in the chat reply. The one exception is a short sourcing note at the end of `body` when the original could not be read and the summary rests on secondary coverage.
- Every `img` must come from the fetched source page. A failed image removes itself at runtime, so a wrong URL silently blanks.
- Escape `&` as `&amp;` only inside raw HTML; in JSON values write plain text and let the builder escape it.
