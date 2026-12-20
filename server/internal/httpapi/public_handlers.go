package httpapi

import (
	"context"
	"io"
	"net/http"

	"github.com/adhupraba/teilo/server/internal/apperr"
)

const joinFallbackHTML = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Teilo</title>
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

// GetAppleAppSiteAssociation implements GET /.well-known/apple-app-site-association.
func (s *Server) GetAppleAppSiteAssociation(ctx context.Context, request GetAppleAppSiteAssociationRequestObject) (GetAppleAppSiteAssociationResponseObject, error) {
	if s.cfg.IOSTeamID == "" || s.cfg.IOSBundleID == "" {
		return GetAppleAppSiteAssociation404ApplicationProblemPlusJSONResponse{
			NotFoundApplicationProblemPlusJSONResponse: NotFoundApplicationProblemPlusJSONResponse(
				ProblemFromError(apperr.NotFound("")),
			),
		}, nil
	}
	doc := map[string]any{
		"applinks": map[string]any{
			"details": []any{
				map[string]any{
					"appIDs": []string{s.cfg.IOSTeamID + "." + s.cfg.IOSBundleID},
					"components": []any{
						map[string]any{"/": "/invite/*"},
						map[string]any{"/": "/join/*"},
					},
				},
			},
		},
	}
	return GetAppleAppSiteAssociation200JSONResponse(doc), nil
}

// GetAssetLinks implements GET /.well-known/assetlinks.json.
func (s *Server) GetAssetLinks(ctx context.Context, request GetAssetLinksRequestObject) (GetAssetLinksResponseObject, error) {
	if s.cfg.AndroidPackageName == "" || s.cfg.AndroidSHA256CertFingerprint == "" {
		return GetAssetLinks404ApplicationProblemPlusJSONResponse{
			NotFoundApplicationProblemPlusJSONResponse: NotFoundApplicationProblemPlusJSONResponse(
				ProblemFromError(apperr.NotFound("")),
			),
		}, nil
	}
	doc := []map[string]any{
		{
			"relation": []string{"delegate_permission/common.handle_all_urls"},
			"target": map[string]any{
				"namespace":                "android_app",
				"package_name":             s.cfg.AndroidPackageName,
				"sha256_cert_fingerprints": []string{s.cfg.AndroidSHA256CertFingerprint},
			},
		},
	}
	return GetAssetLinks200JSONResponse(doc), nil
}

type joinFallbackResponse struct{}

func (joinFallbackResponse) VisitGetJoinFallbackResponse(w http.ResponseWriter) error {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, err := io.WriteString(w, joinFallbackHTML)
	return err
}

// GetJoinFallback implements GET /join/{token}. The page is static and generic:
// it never reflects the token, group or member data.
func (s *Server) GetJoinFallback(ctx context.Context, request GetJoinFallbackRequestObject) (GetJoinFallbackResponseObject, error) {
	return joinFallbackResponse{}, nil
}
