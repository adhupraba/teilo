package httpapi

import (
	"html"
	"sort"
	"strings"

	"github.com/getkin/kin-openapi/openapi3"
)

const joinFallbackHTML = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Teilo invite</title>
<style>
body { font-family: system-ui, sans-serif; margin: 2rem; line-height: 1.5; }
main { max-width: 32rem; margin: 4rem auto; }
</style>
</head>
<body>
<main>
<h1>Teilo</h1>
<p>Open this invite in the Teilo app.</p>
<p><a href="teilo://">Open Teilo</a></p>
</main>
</body>
</html>
`

func buildDocsHTML(spec *openapi3.T) string {
	var b strings.Builder
	b.WriteString(`<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Teilo API documentation</title>
<style>
body { font-family: system-ui, sans-serif; margin: 2rem; line-height: 1.5; }
table { border-collapse: collapse; width: 100%; }
th, td { border: 1px solid #ccc; padding: 0.35rem 0.5rem; text-align: left; vertical-align: top; }
code { font-family: ui-monospace, monospace; }
</style>
</head>
<body>
<h1>Teilo API</h1>
<p>Contract: <a href="/api/openapi.yaml">/api/openapi.yaml</a></p>
<table>
<thead><tr><th>Method</th><th>Path</th><th>Summary</th></tr></thead>
<tbody>
`)
	if spec != nil && spec.Paths != nil {
		methods := []string{"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"}
		paths := spec.Paths.InMatchingOrder()
		sort.Strings(paths)
		for _, path := range paths {
			item := spec.Paths.Find(path)
			if item == nil {
				continue
			}
			ops := item.Operations()
			for _, method := range methods {
				op := ops[method]
				if op == nil {
					continue
				}
				summary := op.Summary
				if summary == "" {
					summary = op.OperationID
				}
				b.WriteString("<tr><td><code>")
				b.WriteString(html.EscapeString(method))
				b.WriteString("</code></td><td><code>")
				b.WriteString(html.EscapeString(path))
				b.WriteString("</code></td><td>")
				b.WriteString(html.EscapeString(summary))
				b.WriteString("</td></tr>\n")
			}
		}
	}
	b.WriteString("</tbody>\n</table>\n</body>\n</html>\n")
	return b.String()
}

// routeFromPattern converts a concrete URL path into a safe route template.
// Secret-bearing join/invite paths retain only their template and unknown
// paths collapse to /unknown.
func routeFromPattern(path string) string {
	if path == "" {
		return "/unknown"
	}
	if strings.HasPrefix(path, "/join/") {
		rest := strings.TrimPrefix(path, "/join/")
		if rest != "" && !strings.Contains(rest, "/") {
			return "/join/{token}"
		}
		return "/unknown"
	}
	if strings.HasPrefix(path, "/v1/invites/") {
		rest := strings.TrimPrefix(path, "/v1/invites/")
		parts := strings.Split(rest, "/")
		if len(parts) == 1 && parts[0] != "" {
			return "/v1/invites/{token}"
		}
		if len(parts) == 2 && parts[0] != "" && parts[1] == "accept" {
			return "/v1/invites/{token}/accept"
		}
		return "/unknown"
	}
	switch path {
	case "/healthz", "/readyz", "/metrics", "/v1/config", "/docs", "/api/openapi.yaml",
		"/.well-known/apple-app-site-association", "/.well-known/assetlinks.json":
		return path
	}
	return "/unknown"
}

// patternToRoute extracts the path template from a ServeMux pattern such as
// "POST /v1/expenses/{id}".
func patternToRoute(pattern string) string {
	pattern = strings.TrimSpace(pattern)
	if idx := strings.IndexByte(pattern, ' '); idx > 0 {
		pattern = strings.TrimSpace(pattern[idx+1:])
	}
	if pattern == "" || pattern == "/" {
		return "/unknown"
	}
	if strings.Contains(pattern, "{$}") {
		pattern = strings.TrimSuffix(pattern, "{$}")
		if pattern == "" {
			return "/unknown"
		}
	}
	return pattern
}
