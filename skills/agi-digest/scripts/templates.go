package main

const head = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Newsreader:ital,opsz,wght@0,6..72,400;0,6..72,500;0,6..72,600;1,6..72,400&family=IBM+Plex+Mono:wght@400;500&display=swap" rel="stylesheet">
`

const indexTemplate = head + `<title>AGI Digest</title>
<link rel="stylesheet" href="digest.css">
</head>
<body>
<div class="wrap">

<div class="topbar">
  <span>Research &middot; Safety &middot; Evals &middot; Policy</span>
  <span>Compiled {{.Compiled}}</span>
</div>

<header class="masthead">
  <h1>AGI <em>Digest</em></h1>
  <div class="range"><b>{{.Range}}</b></div>
</header>

<div class="label"><span class="n">01</span> Top stories</div>

{{with .Lead}}
<article class="lead">
  {{if .Img}}<figure>
    <a class="img" href="items/{{.Slug}}.html"><img src="{{.Img}}" alt="{{.ImgAlt}}" loading="lazy" referrerpolicy="no-referrer" onerror="this.closest('figure').remove()"></a>
    {{if .Caption}}<figcaption>{{.Caption}}</figcaption>{{end}}
  </figure>{{end}}
  <div>
    <div class="kicker"><span class="num">No. 1</span><span class="src">{{.Org}}</span><span>{{.Date}}</span>{{if .Theme}}<span>{{.Theme}}</span>{{end}}<a class="orig" href="{{.URL}}">{{host .URL}} &#8599;</a></div>
    <h2 class="hl"><a href="items/{{.Slug}}.html">{{.Title}}</a></h2>
    <p class="dek">{{.Dek}}</p>
    {{if .Commentary}}<div class="commentary">&#8627; {{range $i, $c := .Commentary}}{{if $i}} &middot; {{end}}<a href="{{$c.URL}}">{{$c.Title}}</a>{{end}}</div>{{end}}
  </div>
</article>
{{end}}

<section class="tops">
{{range $i, $it := .Tops}}  <article>
    {{if $it.Img}}<figure><a class="img" href="items/{{$it.Slug}}.html"><img src="{{$it.Img}}" alt="{{$it.ImgAlt}}" loading="lazy" referrerpolicy="no-referrer" onerror="this.closest('figure').remove()"></a>{{if $it.Caption}}<figcaption>{{$it.Caption}}</figcaption>{{end}}</figure>
    <div class="kicker"><span class="num">No. {{add2 $i}}</span><span class="src">{{$it.Org}}</span><span>{{$it.Date}}</span><a class="orig" href="{{$it.URL}}">{{host $it.URL}} &#8599;</a></div>
    {{else}}<div class="bigdigit">{{add2 $i}}</div>
    <div class="kicker"><span class="src">{{$it.Org}}</span><span>{{$it.Date}}</span><a class="orig" href="{{$it.URL}}">{{host $it.URL}} &#8599;</a></div>
    {{end}}<h3 class="hl"><a href="items/{{$it.Slug}}.html">{{$it.Title}}</a></h3>
    <p class="dek">{{$it.Dek}}</p>
    {{if $it.Commentary}}<div class="commentary">&#8627; {{range $j, $c := $it.Commentary}}{{if $j}} &middot; {{end}}<a href="{{$c.URL}}">{{$c.Title}}</a>{{end}}</div>{{end}}
  </article>
{{end}}</section>

<div class="label"><span class="n">02</span> By theme</div>

<section class="themes">
{{range $col := split .Themes}}  <div>
{{range $t := $col}}    <div class="theme">
      <h3>{{$t.Name}}</h3>
{{range $it := $t.Items}}      <div class="row{{if $it.Img}} has-img{{end}}">
        <div>
          <div class="kicker"><span class="src">{{$it.Org}}</span><span>{{$it.Date}}</span><a class="orig" href="{{$it.URL}}">{{host $it.URL}} &#8599;</a></div>
          <h4 class="hl"><a href="items/{{$it.Slug}}.html">{{$it.Title}}</a></h4>
          <p class="dek">{{$it.Dek}}</p>
        </div>
        {{if $it.Img}}<figure><a class="img" href="items/{{$it.Slug}}.html"><img src="{{$it.Img}}" alt="{{$it.ImgAlt}}" loading="lazy" referrerpolicy="no-referrer" onerror="this.closest('.row').classList.remove('has-img');this.closest('figure').remove()"></a></figure>{{end}}
      </div>
{{end}}    </div>
{{end}}  </div>
{{end}}</section>

{{if .Papers}}<div class="label"><span class="n">03</span> Papers worth reading</div>
<ol class="papers">
{{range .Papers}}  <li>
    <div>
      <div class="kicker"><span class="src">{{.Org}}</span><span>{{.Date}}</span><a class="orig" href="{{.URL}}">{{host .URL}} &#8599;</a></div>
      <h4 class="hl"><a href="items/{{.Slug}}.html">{{.Title}}</a></h4>
      <p class="dek">{{.Dek}}</p>
    </div>
  </li>
{{end}}</ol>
{{end}}
{{if .NotCovered}}<footer>
  <div>
    <h4>Not covered this edition</h4>
    <p>{{.NotCovered}}</p>
  </div>
</footer>
{{end}}
</div>
</body>
</html>
`

const itemTemplate = head + `<title>{{.It.Title}} &middot; AGI Digest</title>
<link rel="stylesheet" href="../digest.css">
</head>
<body>
<div class="wrap">

<div class="bar">
  <a class="wordmark" href="../index.html">AGI <em>Digest</em></a>
  <span class="range">{{.Range}}</span>
  <a class="back" href="../index.html">&#8592; All stories</a>
</div>

<article class="story">
  <div class="kicker"><span class="src">{{.It.Org}}</span><span>{{.It.Date}}</span>{{if .It.Theme}}<span>{{.It.Theme}}</span>{{end}}</div>
  <h1>{{.It.Title}}</h1>
  {{if .It.Standfirst}}<p class="standfirst">{{.It.Standfirst}}</p>{{end}}
  <div class="byline">
    <span>{{if .It.By}}{{.It.By}} &middot; {{end}}{{.It.Org}}</span>
    <a class="orig" href="{{.It.URL}}">Read the original on {{.HostName}} &#8599;</a>
  </div>

  {{if .It.Img}}<figure class="hero">
    <a class="img" href="{{.It.URL}}"><img src="{{.It.Img}}" alt="{{.It.ImgAlt}}" loading="lazy" referrerpolicy="no-referrer" onerror="this.closest('figure').remove()"></a>
    {{if .It.Caption}}<figcaption>{{.It.Caption}}</figcaption>{{end}}
  </figure>{{end}}

  <div class="body">
{{range .It.Body}}    <p>{{.}}</p>
{{end}}  </div>

  {{if .It.Points}}<section class="points">
    <h2>In short</h2>
    <ul>
{{range .It.Points}}      <li>{{.}}</li>
{{end}}    </ul>
  </section>{{end}}

  {{if .It.Further}}<section class="further">
    <h2>Further reading</h2>
    <ul>
{{range .It.Further}}      <li><a href="{{.URL}}">{{.Title}}</a>{{if .Note}}<span>{{.Note}}</span>{{end}}</li>
{{end}}    </ul>
  </section>{{end}}

  <div class="source">
    <span>Summary written for this digest from the source article.</span>
    <a href="{{.It.URL}}">{{.HostName}} &#8599;</a>
  </div>
</article>

<nav class="pager">
  {{if .Prev}}<a href="{{.Prev.Slug}}.html"><span class="dir">&#8592; Previous</span><span class="t">{{.Prev.Title}}</span></a>{{else}}<span></span>{{end}}
  {{if .Next}}<a class="next" href="{{.Next.Slug}}.html"><span class="dir">Next &#8594;</span><span class="t">{{.Next.Title}}</span></a>{{end}}
</nav>

</div>
</body>
</html>
`
