---
name: agi-digest
description: Builds a ranked digest of recent AI research news (AGI, AI safety and alignment, interpretability, capabilities and evals, compute, governance) from a curated list of frontier-lab, safety-org and analyst sources. Use when the user asks for AI research news, an AI safety or AGI roundup, or "what's new in AI research".
allowed-tools: WebFetch, WebSearch, Bash(date:*), Read, Edit
---

# AGI Digest

## Workflow

Copy this checklist and tick items off as you go:

```
- [ ] 1. Set the time window
- [ ] 2. Sweep the source list
- [ ] 3. Catch stories the list missed
- [ ] 4. Filter and score
- [ ] 5. Merge duplicates
- [ ] 6. Write the digest
```

### 1. Set the time window
- Use the window the user gives ("today", "this week", "since Monday").
- If none is given, default to the **last 3 days** and say so in your reply (or in the first line of a Markdown digest).
- Get today's date from the environment (run `date`, or use a time tool if one is available). Never assume it.

### 2. Sweep the source list
Fetch every source in the **Sources** section below with WebFetch. Run independent fetches in parallel, about 6 at a time. Use this prompt for each one:

> "List every post published on or after {start date}: exact title, publication date, full URL, and a one-sentence factual summary. If nothing is in range, say 'none'."

If a source fails, use these fallbacks in order:
1. Fetch the listing page instead of the feed, or the feed instead of the listing page.
2. Run WebSearch with `site:{domain}` plus the current month and year.
3. Record the source under **Couldn't check** in the digest. Never guess what a source posted.

Some feeds are very large. The first chunk returned holds the newest items, so don't page further.

### 3. Catch stories the list missed
Run 2–3 WebSearch queries, such as:
- "frontier AI model release" plus the current month and year
- "AI safety research" plus the current month and year
- "AGI" news this week

Keep a hit only if it is significant and comes from a credible outlet. Label it *(outside source list)*.

### 4. Filter and score
Keep items that match at least one theme:
- **AGI and timelines**: forecasts, transformative AI, automated AI R&D
- **Safety and alignment**: control, scheming, deception, reward hacking, oversight, model welfare
- **Interpretability**
- **Capabilities and evals**: benchmarks, agentic task horizons, capability measurements
- **Dangerous capabilities**: bio, cyber, autonomy, self-replication
- **Frontier models**: releases, system cards, safety frameworks
- **Scaling and compute**: training runs, chips, data centers, scaling laws
- **Governance and policy**: regulation, AISI/CAISI work, lab policies, export controls

Drop customer case studies, product how-tos, hiring posts, events, and pure business news unless it changes the research picture (for example, a big compute deal).

Score each item from 1 to 5:
- **5**: new frontier model or system card, major safety finding, a key eval or measurement result, or a major policy action.
- **3–4**: substantive research post from a listed org.
- **1–2**: minor update or commentary.

Boost items that several sources discuss.

### 5. Merge duplicates
Merge items about the same story into one entry:
- Link the **primary source** first (the lab, org or paper).
- Add up to 2 commentary links under it, such as "Zvi's take" or "Interconnects analysis".

### 6. Write the digest
Build the HTML site by default. Output Markdown in the response only when the user asks for Markdown or plain text.

Voice: write like a tech journalist such as Kevin Roose. Keep it concise, but include enough technical detail that each item tells the reader something concrete.

**HTML (default).** Build the site instead of hand-writing a page:
1. Write an edition JSON file per [references/edition.md](references/edition.md) into a dated folder, e.g. `./agi-digest/{end date}/edition.json`.
2. Write each item's summary from the fetched article. If a source blocks fetching, say so in one line at the end of that item's body and summarize from secondary coverage.
3. Add images (see below).
4. Run `scripts/builddigest.go` (Go, no dependencies) with `-out` set to a `site` folder next to the JSON, and open the generated `index.html` in the browser. Not an Artifact.
5. In the reply, give the full path to `index.html`, the window (and whether it was the default), and the sources you couldn't check.

That gives a front page plus one page per item, each with a longer summary, key points, an image when the source has one, and a link to the original.

Images: give every item you can an image, at least the lead and the top stories.
- WebFetch returns the article body, not the `<head>`, so `og:image` tags are usually invisible. Ask WebFetch for the first meaningful image in the article body (a chart, figure, photo or cover, not an avatar, logo or subscribe badge), with its exact URL and caption. For arXiv papers this is usually `arxiv.org/html/<id>/...` figure 1.
- Use an image only when its caption or surrounding text shows it illustrates the story. Skip images whose content you can't tell.
- If the primary page has none or blocks fetching, use a fitting body image from a commentary page about the same story, and set `caption` to that source (e.g. `"Image: Zvi Mowshowitz"`).
- Never invent or construct an image URL. A relative `src` may be resolved against the page URL; nothing else. Leave `img` empty when no fetched page gives a fitting one.
- Write `imgAlt` from the image's caption or alt text.

**Markdown (on request).** Use this format:

```markdown
# AI Research Digest: {start date} to {end date}

## Top stories
1. **[Title](url)** (Org, date): 1–2 sentences on what it is and why it matters.
   ↳ Commentary: [Zvi](url) · [Import AI](url)

## By theme
### AGI & timelines
- **[Title](url)** (Org, date): one line.
### Safety & alignment
### Interpretability
### Capabilities & evals
### Frontier models
### Compute & scaling
### Governance & policy

## Papers worth reading
## From the forums

---
Couldn't check: {sources that failed, or "none"}
```

Rules (both formats):
- Top stories: 3–5 items, highest score first.
- Themes: every theme in step 4 gets its own section, in that order, with at least one item that is not already in Top stories. If the window has nothing for a theme, backfill it with the most recent qualifying item from up to 14 days before the start date, and name the backfilled items in the reply. Leave a theme empty only if nothing qualifies in that span, and say so in the reply.
- Papers: 3 at most. Forum posts: 2 at most.
- Paraphrase everything. Quote at most one short phrase per source, and only when the exact wording matters.
- Be factual and neutral. Report claims as claims ("METR reports..."), not as settled fact.
- Give every item a date and a link taken from what you fetched. Never invent a URL.
- Keep the Top stories section short enough to read on one screen.

## Maintaining the source list
- If the user says "add X", "remove Y" or "this source is noisy", edit the tables in the Sources section of this file.
- If a source fails 2 runs in a row, suggest a replacement URL or removing it.
- If step 3 keeps surfacing the same outside outlet, suggest adding it.

## Sources

### Frontier labs
| Source | URL | Notes |
|---|---|---|
| OpenAI News | https://openai.com/news/rss.xml | RSS. Skip customer stories and product marketing |
| Anthropic News | https://www.anthropic.com/news | No RSS. Also check https://www.anthropic.com/research |
| Anthropic Alignment Science | https://alignment.anthropic.com/ | No RSS. Posts live at /YYYY/slug/ |
| Transformer Circuits | https://transformer-circuits.pub/ | Interpretability research |
| Google DeepMind | https://deepmind.google/blog/rss.xml | RSS |
| Google Research | https://research.google/blog/ | |
| Meta AI / FAIR | https://ai.meta.com/blog/ | |
| Microsoft Research | https://www.microsoft.com/en-us/research/blog/ | |
| xAI | https://x.ai/news | |
| Mistral | https://mistral.ai/news | |

### Evals, forecasting and measurement
| Source | URL | Notes |
|---|---|---|
| METR | https://metr.org/feed.xml | RSS (large) |
| Epoch AI | https://epoch.ai/blog | No RSS. Includes /data-insights and /publications |
| Epoch Gradient Updates | https://epochai.substack.com/feed | |
| UK AI Security Institute | https://www.aisi.gov.uk/blog | No RSS |
| US CAISI (NIST) | https://www.nist.gov/caisi | |
| Apollo Research | https://www.apolloresearch.ai/blog | |
| AI Futures Project | https://blog.ai-futures.org/ | AI 2027 authors |

### Safety and alignment research
| Source | URL | Notes |
|---|---|---|
| Redwood Research | https://blog.redwoodresearch.org/ | |
| MIRI | https://intelligence.org/blog/ | |
| FAR.AI | https://far.ai/ | Research and blog sections |
| Center for AI Safety newsletter | https://newsletter.safe.ai/ | |
| GovAI | https://www.governance.ai/research | |
| Goodfire | https://www.goodfire.ai/research | Interpretability |
| AI Alignment Forum (curated) | https://www.alignmentforum.org/ | Curated or high-karma posts only |

### Analysts and newsletters
These are commentary, not primary sources. Use them to find stories, then link the primary source.

| Source | URL |
|---|---|
| Import AI (Jack Clark) | https://importai.substack.com/ |
| Don't Worry About the Vase (Zvi Mowshowitz) | https://thezvi.substack.com/ |
| Transformer (Shakeel Hashim) | https://www.transformernews.ai/ |
| Interconnects (Nathan Lambert) | https://www.interconnects.ai/ |
| Rising Tide (Helen Toner) | https://helentoner.substack.com/ |
| Dwarkesh Podcast | https://www.dwarkesh.com/ |
| SemiAnalysis | https://newsletter.semianalysis.com/ |
| Understanding AI (Timothy B. Lee) | https://www.understandingai.org/ |

### Papers
| Source | URL | Notes |
|---|---|---|
| Hugging Face Daily Papers | https://huggingface.co/papers | Strictly theme-matched |

