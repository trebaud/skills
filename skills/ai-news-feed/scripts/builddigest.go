// builddigest renders an AGI Digest edition: one index page plus one page per item.
//
//	go run builddigest.go -data edition.json -css digest.css -out ./build
//
// Input is a JSON edition file (see references/edition.schema.json for the shape).
// Output is <out>/index.html, <out>/items/<slug>.html and <out>/digest.css.
// No third-party dependencies: plain `go run` works offline.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"html/template"
	"os"
	"path/filepath"
	"strings"
)

type Link struct {
	Title string `json:"title"`
	URL   string `json:"url"`
	Note  string `json:"note"`
}

type Item struct {
	Slug       string   `json:"slug"`
	Title      string   `json:"title"`
	Org        string   `json:"org"`
	Date       string   `json:"date"`
	By         string   `json:"by"`
	URL        string   `json:"url"`
	Img        string   `json:"img"`
	ImgAlt     string   `json:"imgAlt"`
	Caption    string   `json:"caption"`
	Theme      string   `json:"theme"`
	Dek        string   `json:"dek"`
	Standfirst string   `json:"standfirst"`
	Body       []string `json:"body"`
	Points     []string `json:"points"`
	Further    []Link   `json:"further"`
	Commentary []Link   `json:"commentary"`
}

type Theme struct {
	Name  string   `json:"name"`
	Items []string `json:"items"`
}

type Edition struct {
	Range      string   `json:"range"`
	Compiled   string   `json:"compiled"`
	NotCovered string   `json:"notCovered"`
	Lead       string   `json:"lead"`
	Tops       []string `json:"tops"`
	Themes     []Theme  `json:"themes"`
	Papers     []string `json:"papers"`
	Items      []Item   `json:"items"`
}

// view types handed to the templates

type indexView struct {
	Range, Compiled, NotCovered string
	Lead                        *Item
	Tops                        []*Item
	Themes                      []themeView
	Papers                      []*Item
}

type themeView struct {
	Name  string
	Items []*Item
}

type itemView struct {
	Range    string
	It       *Item
	Prev     *Item
	Next     *Item
	HostName string
}

func main() {
	data := flag.String("data", "edition.json", "edition JSON file")
	css := flag.String("css", "digest.css", "stylesheet to copy next to the output")
	out := flag.String("out", "build", "output directory")
	flag.Parse()

	ed, err := load(*data)
	if err != nil {
		fail(err)
	}
	if err := render(ed, *css, *out); err != nil {
		fail(err)
	}
	fmt.Printf("wrote %s/index.html and %d item pages\n", *out, len(ed.Items))
}

func fail(err error) {
	fmt.Fprintln(os.Stderr, "builddigest:", err)
	os.Exit(1)
}

func load(path string) (*Edition, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var ed Edition
	dec := json.NewDecoder(strings.NewReader(string(b)))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&ed); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	return &ed, nil
}

// index returns a slug -> item lookup and the reading order used for prev/next.
func index(ed *Edition) (map[string]*Item, []*Item, error) {
	by := make(map[string]*Item, len(ed.Items))
	for i := range ed.Items {
		it := &ed.Items[i]
		if it.Slug == "" {
			return nil, nil, fmt.Errorf("item %q has no slug", it.Title)
		}
		if _, dup := by[it.Slug]; dup {
			return nil, nil, fmt.Errorf("duplicate slug %q", it.Slug)
		}
		by[it.Slug] = it
	}

	var order []*Item
	seen := map[string]bool{}
	add := func(slug string) error {
		it, ok := by[slug]
		if !ok {
			return fmt.Errorf("unknown slug %q referenced in layout", slug)
		}
		if !seen[slug] {
			seen[slug] = true
			order = append(order, it)
		}
		return nil
	}
	if ed.Lead != "" {
		if err := add(ed.Lead); err != nil {
			return nil, nil, err
		}
	}
	for _, s := range ed.Tops {
		if err := add(s); err != nil {
			return nil, nil, err
		}
	}
	for _, t := range ed.Themes {
		for _, s := range t.Items {
			if err := add(s); err != nil {
				return nil, nil, err
			}
		}
	}
	for _, s := range ed.Papers {
		if err := add(s); err != nil {
			return nil, nil, err
		}
	}
	return by, order, nil
}

func render(ed *Edition, cssPath, outDir string) error {
	by, order, err := index(ed)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Join(outDir, "items"), 0o755); err != nil {
		return err
	}
	if b, err := os.ReadFile(cssPath); err == nil {
		if err := os.WriteFile(filepath.Join(outDir, "digest.css"), b, 0o644); err != nil {
			return err
		}
	} else {
		return fmt.Errorf("stylesheet: %w", err)
	}

	pick := func(slugs []string) []*Item {
		out := make([]*Item, 0, len(slugs))
		for _, s := range slugs {
			out = append(out, by[s])
		}
		return out
	}

	iv := indexView{Range: ed.Range, Compiled: ed.Compiled, NotCovered: ed.NotCovered, Tops: pick(ed.Tops), Papers: pick(ed.Papers)}
	if ed.Lead != "" {
		iv.Lead = by[ed.Lead]
	}
	for _, t := range ed.Themes {
		iv.Themes = append(iv.Themes, themeView{Name: t.Name, Items: pick(t.Items)})
	}

	funcs := template.FuncMap{
		"host":  host,
		"split": splitThemes,
		"add2":  func(i int) int { return i + 2 }, // .Tops starts at "No. 2"
	}
	idxTpl := template.Must(template.New("index").Funcs(funcs).Parse(indexTemplate))
	itemTpl := template.Must(template.New("item").Funcs(funcs).Parse(itemTemplate))

	if err := write(filepath.Join(outDir, "index.html"), idxTpl, iv); err != nil {
		return err
	}
	for i, it := range order {
		v := itemView{Range: ed.Range, It: it, HostName: host(it.URL)}
		if i > 0 {
			v.Prev = order[i-1]
		}
		if i+1 < len(order) {
			v.Next = order[i+1]
		}
		if err := write(filepath.Join(outDir, "items", it.Slug+".html"), itemTpl, v); err != nil {
			return err
		}
	}
	return nil
}

func write(path string, t *template.Template, v any) error {
	f, err := os.Create(path)
	if err != nil {
		return err
	}
	defer f.Close()
	return t.Execute(f, v)
}

// host is the bare domain of a URL, for the "read the original" link.
func host(raw string) string {
	s := raw
	for _, p := range []string{"https://", "http://"} {
		s = strings.TrimPrefix(s, p)
	}
	s = strings.TrimPrefix(s, "www.")
	if i := strings.IndexAny(s, "/?#"); i >= 0 {
		s = s[:i]
	}
	return s
}

// splitThemes halves the theme list into two balanced columns, counting items.
func splitThemes(ts []themeView) [][]themeView {
	total := 0
	for _, t := range ts {
		total += len(t.Items) + 1
	}
	half, run, cut := total/2, 0, len(ts)
	for i, t := range ts {
		run += len(t.Items) + 1
		if run >= half {
			cut = i + 1
			break
		}
	}
	if cut > len(ts) {
		cut = len(ts)
	}
	return [][]themeView{ts[:cut], ts[cut:]}
}
