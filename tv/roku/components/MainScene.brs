' IMAXX for Roku — scene logic: catalogue, pages, focus, keys.
' Catalogue: the Catalogue API (CatalogueTask, ApiBase() in source/config.brs) once it has
' published titles; until then pkg:/source/catalog.json (shared/catalog.json, copied by
' tool/sync_tv_assets.sh). Bundled media (art + trailers): MediaBase() from source/config.brs.

sub init()
    m.catalog = ParseJson(ReadAsciiFile("pkg:/source/catalog.json"))
    m.tabNames = ["Home", "Search", "My Space", "Account"]
    m.pages = ["homePage", "searchPage", "mylistPage", "accountPage"]
    m.tab = 0
    m.area = "page"      ' nav | page | details | player
    m.navIndex = 0
    m.detailsId = invalid
    m.returnFocus = invalid
    m.live = false          ' true once the API catalogue replaced the bundled one
    m.tasks = []            ' running CatalogueTasks (kept alive until they answer)
    m.searchSeq = 0

    m.backdrop = m.top.findNode("backdrop")
    m.rails = m.top.findNode("rails")
    m.mylistRails = m.top.findNode("mylistRails")
    m.keyboard = m.top.findNode("keyboard")
    m.searchGrid = m.top.findNode("searchGrid")
    m.dButtons = m.top.findNode("dButtons")
    m.player = m.top.findNode("player")
    m.navHighlight = m.top.findNode("navHighlight")

    buildTabs()
    buildHome()
    buildMyList()
    updateSearch()
    m.top.findNode("tvCode").text = placeholderCode()

    m.rails.observeField("rowItemFocused", "onHomeFocus")
    m.rails.observeField("rowItemSelected", "onHomeSelect")
    m.mylistRails.observeField("rowItemSelected", "onMyListSelect")
    m.keyboard.observeField("text", "updateSearch")
    m.searchGrid.observeField("itemSelected", "onSearchSelect")
    m.dButtons.observeField("buttonSelected", "onDetailsButton")
    m.player.observeField("state", "onPlayerState")

    showTab(0)
    m.rails.setFocus(true)

    ' Ask the API for the TV home (bundled rows stay if it has no titles or is unreachable).
    apiGet("home", "/home?page=home&platform=tv", {})
end sub

' ---------- Catalogue API ----------

sub apiGet(kind as String, path as String, extra as Object)
    req = { kind: kind, path: path }
    req.Append(extra)
    t = CreateObject("roSGNode", "CatalogueTask")
    t.request = req
    t.observeField("response", "onApi")
    m.tasks.Push(t)
    t.control = "RUN"
end sub

function enc(s as String) as String
    return CreateObject("roUrlTransfer").Escape(s)
end function

sub onApi(msg as Object)
    task = msg.getRoSGNode()
    res = msg.getData()
    for i = 0 to m.tasks.Count() - 1
        if m.tasks[i].isSameNode(task)
            m.tasks.Delete(i)
            exit for
        end if
    end for
    if res = invalid then return
    if res.kind = "home" then onApiHome(res)
    if res.kind = "browse" then onApiBrowse(res)
    if res.kind = "title" then onApiTitle(res)
    if res.kind = "trailer" then onApiTrailer(res)
    if res.kind = "search" then onApiSearch(res)
end sub

' API title card → the bundled catalogue's title shape.
function fromCard(c as Object) as Object
    ratings = { U: "U", UA7: "U/A 7+", UA13: "U/A 13+", UA16: "U/A 16+", A: "A" }
    t = m.catalog.titles[c.id]
    if t = invalid then t = {}
    t.id = c.id
    t.slug = c.slug
    if t.slug = invalid then t.slug = c.id
    t.fromApi = true
    t.title = c.title
    t.type = "movie"
    if c.type = "series" then t.type = "show"
    t.year = 0
    if c.releaseYear <> invalid then t.year = c.releaseYear
    t.rating = ""
    if c.ageRating <> invalid and ratings[c.ageRating] <> invalid then t.rating = ratings[c.ageRating]
    if t.duration = invalid then t.duration = ""
    if t.language = invalid then t.language = ""
    if t.genres = invalid then t.genres = []
    if t.starring = invalid then t.starring = []
    if t.synopsis = invalid then t.synopsis = c.shortSynopsis
    if t.synopsis = invalid then t.synopsis = ""
    t.original = false
    t.posterHasTitle = false
    t.trailer = invalid
    t.portraitArt = c.posterUrl
    t.landscapeArt = c.imageUrl
    if t.landscapeArt = invalid then t.landscapeArt = c.thumbnailUrl
    if t.landscapeArt = invalid then t.landscapeArt = c.bannerUrl
    t.progress = 0
    if c.resume <> invalid and c.resume.progressPercent <> invalid then t.progress = c.resume.progressPercent / 100
    m.catalog.titles[c.id] = t
    return t
end function

function railStyle(r as Object) as String
    if r.type = "continue_watching" then return "continue"
    if r.type = "top10" or r.cardStyle = "numbered" then return "top10"
    if r.cardStyle = "landscape" then return "wide"
    return "poster"
end function

sub useApiCatalog(hero as Object, rails as Object)
    m.catalog.hero = hero
    m.catalog.rails = rails
    m.live = true
    buildHome()
    buildMyList()
    updateSearch()
end sub

sub onApiHome(res as Object)
    if not res.ok then return
    hero = []
    rails = []
    for each r in res.data.rows
        ids = []
        for each c in r.items
            ids.Push(fromCard(c).id)
        end for
        if ids.Count() > 0
            if r.type = "hero_banner"
                hero.Append(ids)
            else
                t = r.title
                if t = invalid then t = ""
                rails.Push({ title: t, style: railStyle(r), items: ids })
            end if
        end if
    end for
    if rails.Count() = 0 and hero.Count() = 0
        ' No home rows yet: the newest published titles, if any.
        apiGet("browse", "/browse?limit=24", {})
        return
    end if
    if hero.Count() = 0 then hero = rails[0].items
    useApiCatalog(hero, rails)
end sub

sub onApiBrowse(res as Object)
    if not res.ok or res.data.items = invalid or res.data.items.Count() = 0 then return
    ids = []
    for each c in res.data.items
        ids.Push(fromCard(c).id)
    end for
    useApiCatalog(ids, [{ title: "New on IMAXX", style: "poster", items: ids }])
end sub

sub onApiTitle(res as Object)
    t = title(res.request.id)
    if t = invalid then return
    if not res.ok
        if res.error.code = "TITLE_NOT_FOUND" then t.error = "This title isn't available." else t.error = res.error.message
    else
        d = res.data
        if d.synopsis <> invalid then t.synopsis = d.synopsis
        t.genres = []
        if d.genres <> invalid
            for each g in d.genres
                t.genres.Push(g.name)
            end for
        end if
        t.starring = []
        if d.cast <> invalid
            for each c in d.cast
                t.starring.Push(c.name)
            end for
        end if
        t.director = invalid
        if d.crew <> invalid
            for each c in d.crew
                if c.role = "director" then t.director = c.name
            end for
        end if
        if d.originalLanguage <> invalid then t.language = d.originalLanguage.name
        t.hasTrailer = (d.hasTrailer = true)
        if d.bannerUrl <> invalid then t.landscapeArt = d.bannerUrl
        if t.type = "show"
            n = 0
            if d.seasons <> invalid then n = d.seasons.Count()
            if n = 1
                t.duration = "1 Season"
            else if n > 1
                t.duration = n.ToStr() + " Seasons"
            end if
        else if d.durationSeconds <> invalid
            s = d.durationSeconds
            if s >= 3600
                t.duration = Int(s / 3600).ToStr() + "h " + Int((s mod 3600) / 60).ToStr() + "m"
            else
                t.duration = Int(s / 60).ToStr() + "m"
            end if
        end if
    end if
    m.catalog.titles[t.id] = t
    if m.area = "details" and m.detailsId = t.id then fillDetails(t)
end sub

sub onApiTrailer(res as Object)
    t = title(res.request.id)
    if t = invalid then return
    if not res.ok or res.data.hlsUrl = invalid
        if m.area = "details" then m.top.findNode("dCast").text = t.title + " is coming soon to IMAXX TV"
        return
    end if
    startPlayer(res.data.hlsUrl, t.title + " · Trailer", "hls")
end sub

sub onApiSearch(res as Object)
    if res.request.seq <> m.searchSeq then return   ' an older query
    root = CreateObject("roSGNode", "ContentNode")
    if res.ok
        for each c in res.data.items
            makeItem(root, fromCard(c), true)
        end for
    end if
    m.searchGrid.content = root
end sub

' ---------- data ----------

function title(id as String) as Object
    return m.catalog.titles[id]
end function

function mediaUrl(path as Dynamic) as String
    if path = invalid then return ""
    if Left(path, 4) = "http" then return path   ' API image / video URL
    return MediaBase() + path
end function

' "2015   U/A 13+   2h 43m", skipping what isn't known.
function metaLine(parts as Object) as String
    out = ""
    for each p in parts
        s = p
        if type(p) = "roInt" or type(p) = "roInteger" or type(p) = "Integer"
            if p > 0 then s = p.ToStr() else s = ""
        end if
        if s <> invalid and s <> ""
            if out <> "" then out = out + "   "
            out = out + s
        end if
    end for
    return out
end function

function artPath(t as Object, portrait as Boolean) as Dynamic
    if portrait and t.portraitArt <> invalid then return t.portraitArt
    if t.landscapeArt <> invalid then return t.landscapeArt
    return t.portraitArt
end function

function styleSize(style as String) as Object
    if style = "continue" or style = "wide" then return [400, 225]
    if style = "large" then return [280, 420]
    return [220, 330]
end function

function makeItem(parent as Object, t as Object, portrait as Boolean) as Object
    item = parent.CreateChild("ContentNode")
    item.title = t.title
    item.HDPosterUrl = mediaUrl(artPath(t, portrait))
    item.HDGRIDPOSTERURL = item.HDPosterUrl
    item.addFields({
        titleId: t.id,
        showTitle: not (portrait and t.posterHasTitle = true and t.portraitArt <> invalid),
        progress: t.progress
    })
    if portrait then item.progress = 0
    return item
end function

' Fills a RowList from [{title, style, items}] and sizes each row for its style.
sub fillRows(list as Object, rails as Object)
    root = CreateObject("roSGNode", "ContentNode")
    sizes = []
    heights = []
    for each r in rails
        row = root.CreateChild("ContentNode")
        row.title = r.title
        portrait = not (r.style = "continue" or r.style = "wide")
        for each id in r.items
            t = title(id)
            if t <> invalid then makeItem(row, t, portrait)
        end for
        s = styleSize(r.style)
        sizes.Push(s)
        heights.Push(s[1] + 80)
    end for
    list.rowItemSize = sizes
    list.rowHeights = heights
    list.content = root
end sub

sub buildHome()
    fillRows(m.rails, m.catalog.rails)
    showHero(title(m.catalog.hero[0]))
end sub

sub buildMyList()
    if m.live
        ' TODO(api): /me/watchlist, /me/continue-watching, /me/history need the TV sign-in + a profile.
        fillRows(m.mylistRails, [])
        return
    end if
    cont = []
    mine = []
    for each id in m.catalog.titles
        t = m.catalog.titles[id]
        if t.progress > 0 then cont.Push(id)
        if t.original = true then mine.Push(id)
    end for
    ' TODO(api): profile list + watch history from the backend.
    fillRows(m.mylistRails, [
        { title: "Continue Watching", style: "continue", items: cont },
        { title: "My List", style: "poster", items: mine }
    ])
end sub

function placeholderCode() as String
    ' TODO(api): POST /auth/tv/code and poll until the phone approves it (/auth/tv/approve).
    chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    code = ""
    for i = 1 to 6
        code = code + Mid(chars, Rnd(Len(chars)), 1) + " "
    end for
    return code
end function

' ---------- navigation ----------

sub buildTabs()
    tabs = m.top.findNode("tabs")
    x = 0
    m.tabLabels = []
    m.tabX = []
    for each name in m.tabNames
        l = tabs.CreateChild("Label")
        l.text = name
        l.translation = [x + 24, 4]
        f = CreateObject("roSGNode", "Font")
        f.uri = "font:MediumSystemFontFile"
        f.size = 24
        l.font = f
        l.color = "0xA6A6ACFF"
        w = Len(name) * 15 + 48
        m.tabLabels.Push(l)
        m.tabX.Push([x, w])
        x = x + w + 12
    end for
end sub

sub paintTabs()
    for i = 0 to m.tabLabels.Count() - 1
        l = m.tabLabels[i]
        if m.area = "nav" and i = m.navIndex
            l.color = "0x1A1405FF"
        else if i = m.tab
            l.color = "0xF5F5F4FF"
        else
            l.color = "0xA6A6ACFF"
        end if
    end for
    m.navHighlight.visible = (m.area = "nav")
    if m.area = "nav"
        m.navHighlight.translation = [220 + m.tabX[m.navIndex][0], 0]
        m.navHighlight.width = m.tabX[m.navIndex][1]
    end if
end sub

sub showTab(i as Integer)
    m.tab = i
    for p = 0 to m.pages.Count() - 1
        m.top.findNode(m.pages[p]).visible = (p = i)
    end for
    m.backdrop.visible = (i = 0)
    paintTabs()
end sub

sub focusPage()
    m.area = "page"
    if m.tab = 0 then m.rails.setFocus(true)
    if m.tab = 1 then m.keyboard.setFocus(true)
    if m.tab = 2 then m.mylistRails.setFocus(true)
    if m.tab = 3 then m.top.setFocus(true)
    paintTabs()
end sub

sub focusNav()
    m.area = "nav"
    m.navIndex = m.tab
    m.top.setFocus(true)
    paintTabs()
end sub

' ---------- home ----------

sub showHero(t as Object)
    if t = invalid then return
    m.backdrop.uri = mediaUrl(t.landscapeArt)
    m.top.findNode("heroKicker").visible = (t.original = true)
    m.top.findNode("heroTitle").text = t.title
    genres = ""
    for i = 0 to t.genres.Count() - 1
        if i < 3
            if i > 0 then genres = genres + " · "
            genres = genres + t.genres[i]
        end if
    end for
    m.top.findNode("heroMeta").text = metaLine([t.year, t.rating, t.duration, genres])
    m.top.findNode("heroSynopsis").text = t.synopsis
end sub

function focusedId(list as Object) as Dynamic
    pos = list.rowItemFocused
    if pos = invalid or list.content = invalid then return invalid
    row = list.content.getChild(pos[0])
    if row = invalid then return invalid
    item = row.getChild(pos[1])
    if item = invalid then return invalid
    return item.titleId
end function

function selectedId(list as Object) as Dynamic
    pos = list.rowItemSelected
    row = list.content.getChild(pos[0])
    if row = invalid then return invalid
    item = row.getChild(pos[1])
    if item = invalid then return invalid
    return item.titleId
end function

sub onHomeFocus()
    id = focusedId(m.rails)
    if id <> invalid then showHero(title(id))
end sub

sub onHomeSelect()
    openDetails(selectedId(m.rails), m.rails)
end sub

sub onMyListSelect()
    openDetails(selectedId(m.mylistRails), m.mylistRails)
end sub

' ---------- search ----------

sub updateSearch()
    if m.live
        ' GET /search (2+ characters); stale answers are dropped by seq.
        m.searchSeq = m.searchSeq + 1
        q = m.keyboard.text.Trim()
        if Len(q) < 2
            m.searchGrid.content = CreateObject("roSGNode", "ContentNode")
            return
        end if
        apiGet("search", "/search?limit=40&q=" + enc(Left(q, 100)), { seq: m.searchSeq })
        return
    end if
    q = LCase(m.keyboard.text)
    root = CreateObject("roSGNode", "ContentNode")
    for each id in m.catalog.titles
        t = m.catalog.titles[id]
        if t.fromApi <> true and matches(t, q) then makeItem(root, t, true)
    end for
    m.searchGrid.content = root
end sub

function matches(t as Object, q as String) as Boolean
    if q = "" then return true
    if Instr(1, LCase(t.title), q) > 0 then return true
    for each g in t.genres
        if Instr(1, LCase(g), q) > 0 then return true
    end for
    for each s in t.starring
        if Instr(1, LCase(s), q) > 0 then return true
    end for
    return false
end function

sub onSearchSelect()
    item = m.searchGrid.content.getChild(m.searchGrid.itemSelected)
    if item <> invalid then openDetails(item.titleId, m.searchGrid)
end sub

' ---------- details ----------

sub openDetails(id as Dynamic, from as Object)
    if id = invalid then return
    t = title(id)
    if t = invalid then return
    m.detailsId = id
    m.returnFocus = from
    m.area = "details"
    m.top.findNode(m.pages[m.tab]).visible = false
    m.top.findNode("nav").visible = false
    m.backdrop.visible = true
    fillDetails(t)
    m.top.findNode("detailsPage").visible = true
    m.dButtons.setFocus(true)
    ' API titles: fill in the title page (GET /titles/{slug}).
    if t.fromApi = true then apiGet("title", "/titles/" + enc(t.slug), { id: t.id })
end sub

function sameList(a as Dynamic, b as Object) as Boolean
    if a = invalid or a.Count() <> b.Count() then return false
    for i = 0 to b.Count() - 1
        if a[i] <> b[i] then return false
    end for
    return true
end function

sub fillDetails(t as Object)
    m.backdrop.uri = mediaUrl(t.landscapeArt)
    m.top.findNode("dKicker").visible = (t.original = true)
    m.top.findNode("dTitle").text = t.title
    m.top.findNode("dMeta").text = metaLine([t.year, t.rating, t.duration, t.language])
    m.top.findNode("dSynopsis").text = t.synopsis
    cast = ""
    if t.starring.Count() > 0
        cast = "Starring: "
        for i = 0 to t.starring.Count() - 1
            if i > 0 then cast = cast + ", "
            cast = cast + t.starring[i]
        end for
    end if
    if t.director <> invalid then cast = cast + Chr(10) + "Director: " + t.director
    if t.error <> invalid then cast = t.error
    m.top.findNode("dCast").text = cast

    buttons = []
    m.detailButtons = []
    if t.trailer <> invalid or t.fromApi = true
        if t.fromApi = true
            buttons.Push("Play")
        else if t.progress > 0
            buttons.Push("Resume")
        else
            buttons.Push("Play Trailer")
        end if
        m.detailButtons.Push("play")
    end if
    buttons.Push("My List")
    m.detailButtons.Push("mylist")
    ' Only reset the buttons when they change, so focus isn't lost on refresh.
    if not sameList(m.dButtons.buttons, buttons) then m.dButtons.buttons = buttons
end sub

sub closeDetails()
    m.top.findNode("detailsPage").visible = false
    m.top.findNode("nav").visible = true
    showTab(m.tab)
    m.area = "page"
    if m.tab = 0 then onHomeFocus()
    if m.returnFocus <> invalid then m.returnFocus.setFocus(true) else focusPage()
end sub

sub onDetailsButton()
    action = m.detailButtons[m.dButtons.buttonSelected]
    if action = "play" then play(title(m.detailsId))
    if action = "mylist"
        ' TODO(api): save to the profile's list.
        m.dButtons.buttons = ["In My List"]
    end if
end sub

' ---------- player ----------

' Bundled MP4 trailers, or the API's signed HLS trailer link. The main video needs the
' playback API (Part 8). TODO(video): PlayReady/Widevine DRM (docs/platform-parity.md §4).
sub play(t as Object)
    if t = invalid then return
    if t.fromApi = true
        apiGet("trailer", "/titles/" + enc(t.id) + "/trailer", { id: t.id })
        return
    end if
    if t.trailer = invalid then return
    startPlayer(mediaUrl(t.trailer), t.title, "mp4")
end sub

sub startPlayer(url as String, label as String, format as String)
    m.playReturnArea = m.area
    c = CreateObject("roSGNode", "ContentNode")
    c.url = url
    c.title = label
    c.streamFormat = format
    m.player.content = c
    m.player.visible = true
    m.player.control = "play"
    m.player.setFocus(true)
    m.area = "player"
end sub

sub closePlayer()
    m.player.control = "stop"
    m.player.visible = false
    m.area = m.playReturnArea
    if m.area = "details"
        m.dButtons.setFocus(true)
    else
        focusPage()
    end if
end sub

sub onPlayerState()
    if m.player.state = "finished" or m.player.state = "error" then closePlayer()
end sub

' ---------- keys (only keys the focused node didn't handle reach here) ----------

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false

    if m.area = "player"
        if key = "back" then closePlayer() : return true
        return false
    end if

    if m.area = "details"
        if key = "back" then closeDetails() : return true
        return false
    end if

    if m.area = "nav"
        if key = "left" and m.navIndex > 0
            m.navIndex = m.navIndex - 1 : showTab(m.navIndex) : paintTabs() : return true
        else if key = "right" and m.navIndex < m.tabNames.Count() - 1
            m.navIndex = m.navIndex + 1 : showTab(m.navIndex) : paintTabs() : return true
        else if key = "down" or key = "OK"
            focusPage() : return true
        else if key = "back"
            if m.tab <> 0 then showTab(0) : m.navIndex = 0 : paintTabs() : return true
            return false   ' exits the channel
        end if
        return true
    end if

    ' page
    if key = "play" and m.tab = 0
        play(title(focusedId(m.rails)))
        return true
    end if
    if key = "right" and m.tab = 1 and m.keyboard.isInFocusChain()
        m.searchGrid.setFocus(true) : return true
    end if
    if key = "left" and m.tab = 1 and m.searchGrid.hasFocus()
        m.keyboard.setFocus(true) : return true
    end if
    if key = "up" or key = "back"
        focusNav()
        return true
    end if
    return false
end function
