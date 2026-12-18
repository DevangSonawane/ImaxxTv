' Copied to source/config.brs by scripts/package.sh (config.brs is git-ignored).
' Images + videos stream from here — Roku packages can't bundle large media.
' Dev: the web TV app's media folder served from your computer, e.g.
'   cd tv/web && python3 -m http.server 8766   →   http://<your-computer-ip>:8766/media/
' Prod: the CDN that serves the catalogue artwork and HLS streams.
function MediaBase() as String
    return "http://192.168.1.10:8766/media/"
end function

' Catalogue API (CATALOGUE_API.md). Staging by default.
function ApiBase() as String
    return "https://imaxx-api-746079734000.asia-south1.run.app/api/v1"
end function
