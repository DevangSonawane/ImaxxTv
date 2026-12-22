' IMAXX for Roku — scene logic: catalogue, pages, focus, keys.
' Sign-in: a device code approved on the phone, then a profile (see "sign-in" below).
' Catalogue: the Catalogue API (CatalogueTask, ApiBase() in source/config.brs) once it has
' published titles; until then pkg:/source/catalog.json (shared/catalog.json, copied by
' tool/sync_tv_assets.sh). Bundled media (art + trailers): MediaBase() from source/config.brs.

sub init()
    m.catalog = ParseJson(ReadAsciiFile("pkg:/source/catalog.json"))
    m.tabNames = ["Home", "Search", "My Space", "Account"]
    m.pages = ["homePage", "searchPage", "mylistPage", "accountPage"]
    m.tab = 0
    m.area = "page"      ' nav | page | details | player | profiles | pin | paywall | pay | sheet
    m.navIndex = 0
    m.detailsId = invalid
    m.returnFocus = invalid
    m.live = false          ' true once the API catalogue replaced the bundled one
    m.tasks = []            ' running CatalogueTasks (kept alive until they answer)
    m.searchSeq = 0
    m.session = invalid     ' { accessToken, refreshToken, name } once signed in
    m.profile = invalid     ' { id, name } once picked; its id goes on every call
    m.profiles = []
    m.waiting = []          ' calls waiting for a token refresh
    m.refreshing = false
    m.signSeq = 0           ' drops answers for an older device code
    m.deviceCode = invalid
    m.space = {}
    m.playing = invalid     ' the main video on screen: title, episode, session
    m.playSeq = 0
    m.reloadedAt = 0
    m.plan = invalid        ' the last entitlements
    m.wall = invalid        ' the open paywall: { what, from, ways }
    m.pay = invalid         ' the payment on screen: { order, sheet, status, code, until, every }
    m.paySeq = 0            ' drops answers for an older payment

    m.backdrop = m.top.findNode("backdrop")
    m.rails = m.top.findNode("rails")
    m.mylistRails = m.top.findNode("mylistRails")
    m.keyboard = m.top.findNode("keyboard")
    m.searchGrid = m.top.findNode("searchGrid")
    m.dButtons = m.top.findNode("dButtons")
    m.player = m.top.findNode("player")
    m.navHighlight = m.top.findNode("navHighlight")
    m.episodes = m.top.findNode("episodes")
    m.accountButtons = m.top.findNode("accountButtons")
    m.profileList = m.top.findNode("profileList")
    m.pinPad = m.top.findNode("pinPad")
    m.pollTimer = m.top.findNode("pollTimer")
    m.beatTimer = m.top.findNode("beatTimer")
    m.wButtons = m.top.findNode("wButtons")
    m.unlockTimer = m.top.findNode("unlockTimer")
    m.pButtons = m.top.findNode("pButtons")
    m.payTimer = m.top.findNode("payTimer")
    m.toastTimer = m.top.findNode("toastTimer")
    m.player.SetCertificatesFile("common:/certs/ca-bundle.crt")
    m.player.InitClientCertificates()

    initSheets()
    fillAccountButtons()
    buildTabs()
    buildHome()
    buildMyList()
    updateSearch()

    m.rails.observeField("rowItemFocused", "onHomeFocus")
    m.rails.observeField("rowItemSelected", "onHomeSelect")
    m.mylistRails.observeField("rowItemSelected", "onMyListSelect")
    m.keyboard.observeField("text", "updateSearch")
    m.searchGrid.observeField("itemSelected", "onSearchSelect")
    m.dButtons.observeField("buttonSelected", "onDetailsButton")
    m.player.observeField("state", "onPlayerState")
    m.player.observeField("position", "onPlayerPosition")
    m.episodes.observeField("itemSelected", "onEpisode")
    m.accountButtons.observeField("buttonSelected", "onAccountButton")
    m.profileList.observeField("itemSelected", "onProfile")
    m.pinPad.observeField("pin", "onPin")
    m.pollTimer.observeField("fire", "onPoll")
    m.beatTimer.observeField("fire", "onBeat")
    m.wButtons.observeField("buttonSelected", "onPaywallButton")
    m.unlockTimer.observeField("fire", "checkPaid")
    m.pButtons.observeField("buttonSelected", "onPayButton")
    m.payTimer.observeField("fire", "onPayTick")
    m.toastTimer.observeField("fire", "hideToast")

    showTab(0)
    m.rails.setFocus(true)

    ' The saved sign-in first, then the home (onRegistry).
    runTask({ kind: "registry", registry: "load" })
end sub

' The TV home (bundled rows stay if the API has no titles or is unreachable). With a profile
' it has continue watching, the age limit and the kids home.
sub loadHome()
    apiGet("home", "/home?page=home&platform=tv", {})
end sub

' ---------- Catalogue API ----------

sub runTask(req as Object)
    t = CreateObject("roSGNode", "CatalogueTask")
    t.request = req
    t.observeField("response", "onApi")
    m.tasks.Push(t)
    t.control = "RUN"
end sub

sub apiGet(kind as String, path as String, extra as Object)
    apiSend(kind, "GET", path, invalid, extra)
end sub

' [body]: an associative array whose keys are quoted or set with [ ], so their case is kept.
sub apiSend(kind as String, method as String, path as String, body as Dynamic, extra as Object)
    req = { kind: kind, method: method, path: path }
    if body <> invalid then req.body = FormatJson(body)
    req.Append(extra)
    addSession(req)
    runTask(req)
end sub

sub addSession(req as Object)
    req.token = ""
    req.profileId = ""
    if m.session = invalid or req.open = true then return
    req.token = m.session.accessToken
    if m.profile <> invalid then req.profileId = m.profile.id
end sub

function enc(s as String) as String
    return s.EncodeUriComponent()
end function

sub onApi(msg as Object)
    handleApi(msg)
    ' Whatever the answer opened, maintenance and forced updates stay on top.
    if m.gate and m.area <> "sheet"
        if m.area = "player" then closePlayer()
        m.sheetFrom = m.area
        drawSheet()
    end if
end sub

sub handleApi(msg as Object)
    task = msg.getRoSGNode()
    res = msg.getData()
    for i = 0 to m.tasks.Count() - 1
        if m.tasks[i].isSameNode(task)
            m.tasks.Delete(i)
            exit for
        end if
    end for
    if res = invalid then return
    if not res.ok and res.error.code = "MAINTENANCE" then cover("We'll be back soon", textOf(res.error.message))
    if not res.ok and handleAuthError(res) then return
    if res.kind = "registry" then onRegistry(res)
    if res.kind = "refresh" then onRefreshed(res)
    if res.kind = "code" then onDeviceCode(res)
    if res.kind = "poll" then onPolled(res)
    if res.kind = "me" then onMe(res)
    if res.kind = "plan" then onPlan(res)
    if res.kind = "payCode" then onPayCode(res)
    if res.kind = "payStatus" then onPayStatus(res)
    if res.kind = "profiles" then onProfiles(res)
    if res.kind = "profile" then onProfileOpened(res)
    if res.kind = "unlock" then onUnlocked(res)
    if res.kind = "space" then onSpace(res)
    if res.kind = "mylist" then onListChanged(res)
    if res.kind = "episodes" then onEpisodes(res)
    if res.kind = "play" then onPlay(res)
    if res.kind = "watched" then onWatched(res)
    if res.kind = "home" then onApiHome(res)
    if res.kind = "browse" then onApiBrowse(res)
    if res.kind = "title" then onApiTitle(res)
    if res.kind = "trailer" then onApiTrailer(res)
    if res.kind = "search" then onApiSearch(res)
    if res.kind = "beat" then onBeatAnswer(res)
    if res.kind = "config" then onConfig(res)
    if res.kind = "sheet" then onSheetData(res)
    if res.kind = "release" then onReleased(res)
    if res.kind = "rated" then onRated(res)
    if res.kind = "reported" then onReported(res)
    if res.kind = "menu" then onMenu(res)
    if res.kind = "unread" then onUnread(res)
    if res.kind = "link" then onNoticeTitle(res)
    if res.kind = "readAll" then onReadAll(res)
end sub

' Expired token: one refresh, then every waiting call goes again (refresh tokens are
' single-use). Dead sign-in: signed out. Locked profile: back to the profiles.
' True when the answer needs no further handling.
function handleAuthError(res as Object) as Boolean
    req = res.request
    if req.token = invalid or req.token = "" then return false
    code = res.error.code
    if res.status = 401 and code = "TOKEN_EXPIRED" and req.retried <> true
        m.waiting.Push(req)
        if not m.refreshing
            m.refreshing = true
            apiSend("refresh", "POST", "/auth/refresh", { "refreshToken": m.session.refreshToken }, { open: true })
        end if
        return true
    end if
    dead = { UNAUTHORIZED: true, INVALID_TOKEN: true, SESSION_REVOKED: true, REFRESH_TOKEN_EXPIRED: true, INVALID_REFRESH_TOKEN: true, TOKEN_EXPIRED: true }
    if res.status = 401 and dead[code] = true
        if m.session <> invalid and m.session.accessToken = req.token then forgetSession("You were signed out. Please sign in again.")
        return true
    end if
    if code = "ACCOUNT_BLOCKED"
        if m.session <> invalid then forgetSession("This account is blocked. Please contact support.")
        return true
    end if
    if code = "PROFILE_LOCKED" and Left(req.path, 9) <> "/profiles"
        if m.profile <> invalid
            m.profile = invalid
            if m.area = "player" then closePlayer()
            openProfiles()
            toast("This profile is locked. Enter its PIN again.")
        end if
        return true
    end if
    return false
end function

sub onRefreshed(res as Object)
    m.refreshing = false
    calls = m.waiting
    m.waiting = []
    if m.session = invalid then return
    if res.ok
        m.session.accessToken = res.data.accessToken
        if res.data.refreshToken <> invalid then m.session.refreshToken = res.data.refreshToken
        saveSession()
        for each req in calls
            req.retried = true
            addSession(req)
            runTask(req)
        end for
    else if res.status <> 0 and res.status <> 429 and res.status < 500
        forgetSession("You were signed out. Please sign in again.")
    else
        toast(res.error.message)
        if m.pay <> invalid then payIn(m.pay.every)     ' its call was dropped with the others
    end if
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
    t.resume = c.resume
    t.comingSoon = isFuture(c.publishAt)
    m.catalog.titles[c.id] = t
    return t
end function

function isFuture(iso as Dynamic) as Boolean
    if iso = invalid then return false
    d = CreateObject("roDateTime")
    d.FromISO8601String(iso)
    return d.AsSeconds() > CreateObject("roDateTime").AsSeconds()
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
    loadMenus()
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
                if textOf(r.subtitle) <> "" then t = t + "   ·   " + r.subtitle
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
        t.score = d.rating
        t.categories = d.categories
        t.people = []
        seen = {}
        for each group in [d.cast, d.crew]
            if group <> invalid
                for each c in group
                    if c.personId <> invalid and seen[c.personId] <> true
                        seen[c.personId] = true
                        t.people.Push({ id: c.personId, name: c.name })
                    end if
                end for
            end if
        end for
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
        if d.isComingSoon <> invalid then t.comingSoon = d.isComingSoon
        if d.viewer <> invalid
            t.inList = (d.viewer.inWatchlist = true)
            t.resume = d.viewer.resume
            t.myReview = d.viewer.myReview
        end if
        if t.type = "show" and d.seasons <> invalid
            t.episodes = {}
            t.seasonNumbers = []
            for each sn in d.seasons
                t.seasonNumbers.Push(sn.seasonNumber)
                apiGet("episodes", "/titles/" + enc(t.slug) + "/seasons/" + sn.seasonNumber.ToStr() + "/episodes", { id: t.id, season: sn.seasonNumber })
            end for
        end if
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
    if t = invalid or res.request.seq <> m.playSeq then return
    if not res.ok or res.data.hlsUrl = invalid
        toast(t.title + " is coming soon to IMAXX TV")
        return
    end if
    startPlayer(res.data.hlsUrl, t.title + " · Trailer", "hls", 0)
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
    note = m.top.findNode("mylistNote")
    if m.live
        rows = []
        addRow(rows, "Continue Watching", "continue", m.space.resume)
        addRow(rows, "My List", "poster", m.space.list)
        addRow(rows, "Watch History", "poster", m.space.history)
        note.text = ""
        if m.profile = invalid
            note.text = "Sign in on the Account tab to see your list and continue watching."
        else if rows.Count() = 0
            note.text = "Titles you save or start watching show up here."
        end if
        fillRows(m.mylistRails, rows)
        return
    end if
    cont = []
    mine = []
    for each id in m.catalog.titles
        t = m.catalog.titles[id]
        if t.progress > 0 then cont.Push(id)
        if t.original = true then mine.Push(id)
    end for
    fillRows(m.mylistRails, [
        { title: "Continue Watching", style: "continue", items: cont },
        { title: "My List", style: "poster", items: mine }
    ])
end sub

sub addRow(rows as Object, name as String, style as String, ids as Dynamic)
    if ids = invalid or ids.Count() = 0 then return
    rows.Push({ title: name, style: style, items: ids })
end sub

' Continue watching, my list and history of the profile.
sub loadSpace()
    if m.profile = invalid or not m.live then return
    apiGet("space", "/me/continue-watching?limit=20", { part: "resume" })
    apiGet("space", "/me/watchlist?limit=40", { part: "list" })
    apiGet("space", "/me/history?limit=40", { part: "history" })
end sub

sub onSpace(res as Object)
    if not res.ok then return
    list = res.data
    if type(list) = "roAssociativeArray" then list = list.items
    ids = []
    if list <> invalid
        for each c in list
            ids.Push(fromCard(c).id)
        end for
    end if
    m.space[res.request.part] = ids
    buildMyList()
end sub

' ---------- sign-in ----------

sub onRegistry(res as Object)
    if res.request.registry <> "load" then return
    if res.autoplay = "off"
        m.autoplay = false
        fillAccountButtons()
    end if
    if res.data <> "" then m.session = ParseJson(res.data)
    if m.session = invalid
        loadHome()
    else
        openProfiles()
    end if
end sub

sub saveSession()
    value = ""
    if m.session <> invalid
        value = FormatJson({ "accessToken": m.session.accessToken, "refreshToken": m.session.refreshToken, "name": m.session.name })
    end if
    runTask({ kind: "registry", registry: "save", value: value })
end sub

sub forgetSession(message as String)
    if m.area = "player" then closePlayer()
    clearSheets()
    if m.area = "player" then closePlayer()
    if m.area = "details" then closeDetails()
    m.reason = message
    m.unread = 0
    m.session = invalid
    m.profile = invalid
    m.space = {}
    m.plan = invalid
    saveSession()
    closeOverlays()
    showTab(0)
    focusPage()
    loadHome()
    if message <> "" then toast(message)
end sub

' Account tab: the device code, or who is signed in.
sub showAccount()
    signedIn = (m.session <> invalid)
    m.top.findNode("signInGroup").visible = not signedIn
    m.top.findNode("signedInGroup").visible = signedIn
    if signedIn
        m.top.findNode("accountName").text = "Signed in as " + m.session.name
        watching = ""
        if m.profile <> invalid then watching = "Watching as " + m.profile.name
        m.top.findNode("accountProfile").text = watching
        showPlan()
        apiGet("plan", "/me/entitlements", {})
        loadUnread()
    else
        startSignIn()
    end if
end sub

sub startSignIn()
    stopSignIn()
    m.top.findNode("tvCode").text = ". . ."
    device = { "deviceId": CreateObject("roDeviceInfo").GetChannelClientId(), "platform": "roku", "deviceName": "Roku", "appVersion": AppVersion() }
    apiSend("code", "POST", "/auth/device/code", { "device": device }, { open: true, seq: m.signSeq })
end sub

sub stopSignIn()
    m.signSeq = m.signSeq + 1
    m.deviceCode = invalid
    m.pollTimer.control = "stop"
    if m.pay = invalid then hideQr()
end sub

sub onDeviceCode(res as Object)
    if res.request.seq <> m.signSeq then return
    if not res.ok
        m.top.findNode("tvCode").text = "- - -"
        m.top.findNode("signInNote").text = res.error.message + " Press OK to try again."
        return
    end if
    m.deviceCode = res.data.deviceCode
    m.codeUntil = CreateObject("roDateTime").AsSeconds() + res.data.expiresIn
    m.pollEvery = res.data.interval
    m.top.findNode("tvCode").text = res.data.userCode
    ' The activate page still points at localhost on the backend: show it once it is public.
    note = "Press OK for a new code, ✱ for help."
    url = res.data.verificationUrl
    drawQr(res.data.verificationUrlComplete, "Scan to sign in")
    if isPublic(url) then note = "Or go to " + url + "   ·   " + note
    if m.reason <> "" then note = m.reason + "   ·   " + note
    m.top.findNode("signInNote").text = note
    pollIn(m.pollEvery)
end sub

sub pollIn(seconds as Integer)
    m.pollTimer.control = "stop"
    m.pollTimer.duration = seconds
    m.pollTimer.control = "start"
end sub

sub onPoll()
    if m.deviceCode = invalid then return
    if CreateObject("roDateTime").AsSeconds() > m.codeUntil
        startSignIn()
        return
    end if
    apiSend("poll", "POST", "/auth/device/token", { "deviceCode": m.deviceCode }, { open: true, seq: m.signSeq })
end sub

sub onPolled(res as Object)
    if res.request.seq <> m.signSeq then return
    if not res.ok
        if res.status = 429
            pollIn(m.pollEvery * 2)
        else if res.status = 0 or res.status >= 500
            pollIn(m.pollEvery)
        else
            m.top.findNode("signInNote").text = res.error.message + " Press OK to try again."
        end if
        return
    end if
    if res.data.status = "expired"
        startSignIn()
        return
    else if res.data.status <> "approved"
        pollIn(m.pollEvery)
        return
    end if

    ' The tokens sit next to `status`, or in a nested object.
    login = res.data
    if login.accessToken = invalid
        for each key in res.data
            part = res.data[key]
            if type(part) = "roAssociativeArray"
                if part.accessToken <> invalid then login = part
            end if
        end for
    end if
    if login.accessToken = invalid
        m.top.findNode("signInNote").text = "Sign-in failed. Press OK to try again."
        return
    end if
    stopSignIn()
    m.reason = ""
    user = login.user
    if user = invalid then user = res.data.user
    m.session = { accessToken: login.accessToken, refreshToken: login.refreshToken, name: userName(user) }
    saveSession()
    if user = invalid then apiGet("me", "/me", {})
    openProfiles()
end sub

function userName(user as Dynamic) as String
    if user <> invalid
        if user.name <> invalid then return user.name
        if user.email <> invalid then return user.email
        if user.phone <> invalid then return user.phone
    end if
    return "you"
end function

sub onMe(res as Object)
    if not res.ok or m.session = invalid then return
    m.session.name = userName(res.data)
    saveSession()
end sub

sub fillAccountButtons()
    inbox = "Notifications"
    if m.unread > 0 then inbox = inbox + " (" + m.unread.ToStr() + ")"
    auto = "Autoplay next episode: On"
    if not m.autoplay then auto = "Autoplay next episode: Off"
    buttons = ["Switch profile", inbox, "Help", auto, "Sign out"]
    acts = ["profiles", "inbox", "help", "autoplay", "signOut"]
    ' Nothing to change while a change is waiting, or on a plan from support.
    plan = ""
    if m.plan <> invalid
        if m.plan.subscription = invalid
            plan = "Choose a plan"
        else if selfServe(m.plan.subscription) and m.plan.upcoming = invalid
            plan = "Change plan"
        end if
    end if
    if plan <> ""
        buttons.Unshift(plan)
        acts.Unshift("plans")
    end if
    if sameList(m.accountButtons.buttons, buttons) then return
    ' New buttons put the focus on the first one: keep it on the same action.
    was = invalid
    if m.accountActs <> invalid then was = m.accountActs[m.accountButtons.buttonFocused]
    m.accountActs = acts
    m.accountButtons.buttons = buttons
    for i = 0 to acts.Count() - 1
        if was <> invalid and acts[i] = was then m.accountButtons.focusButton = i
    end for
end sub

sub onAccountButton()
    act = m.accountActs[m.accountButtons.buttonSelected]
    if act = "plans"
        openPlans()
    else if act = "profiles"
        openProfiles()
    else if act = "inbox"
        if m.profile = invalid then openProfiles() else openInbox()
    else if act = "help"
        openHelp()
    else if act = "autoplay"
        m.autoplay = not m.autoplay
        value = "on"
        if not m.autoplay then value = "off"
        runTask({ kind: "registry", registry: "autoplay", value: value })
        fillAccountButtons()
    else if act = "signOut"
        apiSend("logout", "POST", "/auth/logout", invalid, {})
        forgetSession("")
    end if
end sub

' ---------- who's watching + PIN (profiles are created and edited on the phone) ----------

sub openProfiles()
    clearSheets()
    closeOverlays()
    m.area = "profiles"
    m.top.findNode(m.pages[m.tab]).visible = false
    m.top.findNode("detailsPage").visible = false
    m.top.findNode("nav").visible = false
    m.backdrop.visible = false
    m.profileList.content = CreateObject("roSGNode", "ContentNode")
    m.top.findNode("profilesNote").text = "Loading…"
    m.top.findNode("profilesPage").visible = true
    m.top.setFocus(true)
    apiGet("profiles", "/profiles", {})
end sub

sub onProfiles(res as Object)
    if m.area <> "profiles" then return
    if not res.ok
        m.top.findNode("profilesNote").text = res.error.message + " Press OK to try again."
        return
    end if
    m.top.findNode("profilesNote").text = ""
    m.profiles = res.data.profiles
    root = CreateObject("roSGNode", "ContentNode")
    for each p in m.profiles
        item = root.CreateChild("ContentNode")
        item.title = p.name
        if p.isKids = true then item.title = item.title + "   ·   Kids"
        if p.requiresPin = true then item.title = item.title + "   ·   PIN"
    end for
    m.profileList.content = root
    m.profileList.setFocus(true)
end sub

sub onProfile()
    p = m.profiles[m.profileList.itemSelected]
    if p = invalid then return
    m.picked = p
    if p.requiresPin = true then openPin() else openProfile()
end sub

sub openProfile()
    apiGet("profile", "/profiles/" + enc(m.picked.id), {})
end sub

sub onProfileOpened(res as Object)
    if m.area <> "profiles" and m.area <> "pin" then return
    if not res.ok
        if res.error.code = "PROFILE_LOCKED" then openPin() else toast(res.error.message)
        return
    end if
    m.profile = { id: res.data.id, name: res.data.name }
    m.space = {}
    closeOverlays()
    showTab(0)
    focusPage()
    loadHome()
end sub

sub openPin()
    m.area = "pin"
    m.top.findNode("profilesPage").visible = false
    m.top.findNode("pinTitle").text = "Enter the PIN for " + m.picked.name
    m.top.findNode("pinNote").text = ""
    m.pinPad.pin = ""
    m.top.findNode("pinPage").visible = true
    m.pinPad.setFocus(true)
end sub

sub onPin()
    if m.area <> "pin" or Len(m.pinPad.pin) < 4 then return
    apiSend("unlock", "POST", "/profiles/" + enc(m.picked.id) + "/verify-pin", { "pin": m.pinPad.pin }, {})
end sub

sub onUnlocked(res as Object)
    if m.area <> "pin" then return
    if res.ok
        openProfile()
        return
    end if
    note = res.error.message
    if res.error.code = "PIN_INVALID"
        note = "Wrong PIN."
        if res.error.details <> invalid and res.error.details.attemptsLeft <> invalid
            note = note + " Tries left: " + res.error.details.attemptsLeft.ToStr()
        end if
    end if
    m.top.findNode("pinNote").text = note
    m.pinPad.pin = ""
end sub

sub closeOverlays()
    stopPay()
    stopPaywall()
    m.top.findNode("profilesPage").visible = false
    m.top.findNode("pinPage").visible = false
    m.top.findNode("nav").visible = true
end sub

sub toast(message as String)
    m.top.findNode("toastLabel").text = message
    m.top.findNode("toast").visible = true
    m.toastTimer.control = "stop"
    m.toastTimer.control = "start"
end sub

sub hideToast()
    m.top.findNode("toast").visible = false
end sub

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
    if i = 2 then loadSpace()
    if i = 3 then showAccount() else stopSignIn()
    paintTabs()
end sub

sub focusPage()
    m.area = "page"
    if m.tab = 0 then m.rails.setFocus(true)
    if m.tab = 1 then m.keyboard.setFocus(true)
    if m.tab = 2 then m.mylistRails.setFocus(true)
    if m.tab = 3
        if m.session <> invalid then m.accountButtons.setFocus(true) else m.top.setFocus(true)
    end if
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
    at = list.rowItemFocused
    if at = invalid or list.content = invalid then return invalid
    row = list.content.getChild(at[0])
    if row = invalid then return invalid
    item = row.getChild(at[1])
    if item = invalid then return invalid
    return item.titleId
end function

function selectedId(list as Object) as Dynamic
    at = list.rowItemSelected
    row = list.content.getChild(at[0])
    if row = invalid then return invalid
    item = row.getChild(at[1])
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

sub openDetails(id as Dynamic, from as Dynamic)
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
    m.top.findNode("dMeta").text = metaLine([scoreText(t), t.year, t.rating, t.duration, t.language])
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
    if t.trailer <> invalid or (t.fromApi = true and t.comingSoon <> true)
        if t.fromApi = true
            buttons.Push(playLabel(t))
        else if t.progress > 0
            buttons.Push("Resume")
        else
            buttons.Push("Play Trailer")
        end if
        m.detailButtons.Push("play")
    end if
    if t.fromApi = true and t.hasTrailer = true
        buttons.Push("Trailer")
        m.detailButtons.Push("trailer")
    end if
    if t.inList = true then buttons.Push("In My List") else buttons.Push("My List")
    m.detailButtons.Push("mylist")
    if t.fromApi = true
        buttons.Push("Rate, report, cast & more")
        m.detailButtons.Push("more")
    end if
    soon = ""
    if t.comingSoon = true then soon = "Coming soon"
    m.top.findNode("dSoon").text = soon
    ' Only reset the buttons when they change, so focus isn't lost on refresh.
    if not sameList(m.dButtons.buttons, buttons) then m.dButtons.buttons = buttons
    fillEpisodes(t)
end sub

' "Resume S1 E3" / "Resume" / "Play"
function playLabel(t as Object) as String
    label = "Play"
    if t.resume = invalid then return label
    if t.resume.positionSeconds <> invalid and t.resume.positionSeconds > 0 then label = "Resume"
    if t.resume.episodeNumber <> invalid then label = label + " " + episodeLabel(t.resume.seasonNumber, t.resume.episodeNumber)
    return label
end function

function episodeLabel(season as Dynamic, number as Dynamic) as String
    return "S" + season.ToStr() + " E" + number.ToStr()
end function

sub onEpisodes(res as Object)
    t = title(res.request.id)
    if t = invalid or not res.ok then return
    t.episodes[res.request.season.ToStr()] = res.data.episodes
    if m.area = "details" and m.detailsId = t.id then fillEpisodes(t)
end sub

' Every season's episodes in one list, right of the title (→ from the buttons).
sub fillEpisodes(t as Object)
    root = CreateObject("roSGNode", "ContentNode")
    m.episodeRefs = []
    if t.seasonNumbers <> invalid
        for each n in t.seasonNumbers
            list = t.episodes[n.ToStr()]
            if list <> invalid
                for each e in list
                    label = episodeLabel(n, e.episodeNumber)
                    item = root.CreateChild("ContentNode")
                    item.title = label + "   " + e.title
                    if e.isFree = true then item.title = item.title + "   ·   Free"
                    m.episodeRefs.Push({ id: e.id, label: label })
                end for
            end if
        end for
    end if
    ' Same count = same episodes: keep the list's focus.
    if m.episodes.content = invalid or m.episodes.content.getChildCount() <> root.getChildCount() or m.episodesOf <> t.id
        m.episodes.content = root
        m.episodesOf = t.id
    end if
    m.episodes.visible = (m.episodeRefs.Count() > 0)
end sub

sub onEpisode()
    e = m.episodeRefs[m.episodes.itemSelected]
    if e <> invalid then playEpisode(title(m.detailsId), e)
end sub

sub closeDetails()
    hideDetails()
    if m.returnFocus <> invalid then m.returnFocus.setFocus(true) else focusPage()
end sub

sub hideDetails()
    m.top.findNode("detailsPage").visible = false
    m.top.findNode("nav").visible = true
    showTab(m.tab)
    m.area = "page"
    if m.tab = 0 then onHomeFocus()
end sub

sub onDetailsButton()
    action = m.detailButtons[m.dButtons.buttonSelected]
    if action = "play" then play(title(m.detailsId))
    if action = "trailer" then playTrailer(title(m.detailsId))
    if action = "mylist" then toggleList(title(m.detailsId))
    if action = "more" then openMore(title(m.detailsId))
end sub

sub toggleList(t as Object)
    if t.fromApi <> true
        m.dButtons.buttons = ["In My List"]
        return
    end if
    if m.profile = invalid
        needSignIn()
        return
    end if
    method = "PUT"
    if t.inList = true then method = "DELETE"
    apiSend("mylist", method, "/me/watchlist/" + enc(t.id), invalid, { id: t.id })
end sub

sub onListChanged(res as Object)
    t = title(res.request.id)
    if t = invalid then return
    if not res.ok
        toast(res.error.message)
        return
    end if
    t.inList = (res.request.method = "PUT")
    if m.area = "details" and m.detailsId = t.id then fillDetails(t)
end sub

' Playing needs a login, even for free titles.
sub needSignIn()
    if m.session <> invalid
        openProfiles()
        return
    end if
    if m.area = "details" then closeDetails()
    showTab(3)
    focusPage()
    toast("Sign in to watch")
end sub

' ---------- plans and paywall: the phone pays, this channel shows the code (TV_QR_PAYMENTS_API.md) ----------

' "₹99", "₹1,499", "₹15.10" (Indian digit grouping).
function rupees(n as Dynamic) as String
    whole = Int(n)
    paise = Int((n - whole) * 100 + 0.5)
    if paise = 100
        whole = whole + 1
        paise = 0
    end if
    s = whole.ToStr()
    out = s
    if whole >= 1000
        out = Right(s, 3)
        s = Left(s, Len(s) - 3)
    else
        s = ""
    end if
    while Len(s) > 0
        part = s
        if Len(s) > 2 then part = Right(s, 2)
        out = part + "," + out
        s = Left(s, Len(s) - Len(part))
    end while
    if paise > 0
        p = paise.ToStr()
        if paise < 10 then p = "0" + p
        out = out + "." + p
    end if
    return Chr(8377) + out
end function

' "2027-01-20T…Z" → "20 Jan 2027"
function shortDate(iso as String) as String
    d = CreateObject("roDateTime")
    d.FromISO8601String(iso)
    d.ToLocalTime()
    months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    return d.GetDayOfMonth().ToStr() + " " + months[d.GetMonth() - 1] + " " + d.GetYear().ToStr()
end function

' Changes when anything was bought, changed, extended or ended.
function fingerprint(e as Object) as String
    out = ""
    if e.subscription <> invalid
        if e.subscription.plan <> invalid then out = out + textOf(e.subscription.plan.id)
        out = out + " " + textOf(e.subscription.endsAt)
    end if
    if e.upcoming <> invalid and e.upcoming.plan <> invalid then out = out + "|" + textOf(e.upcoming.plan.id)
    for each owned in [e.rentals, e.purchases]
        if owned <> invalid
            for each o in owned
                if o.title <> invalid then out = out + "|" + textOf(o.title.id) + " " + textOf(o.expiresAt)
            end for
        end if
    end for
    return out
end function

function textOf(v as Dynamic) as String
    if v = invalid then return ""
    return v
end function

' GET /me/entitlements: the Account tab, and every 10 s on the paywall.
sub onPlan(res as Object)
    if m.session = invalid then return
    before = m.plan
    if res.ok
        m.plan = res.data
        if m.plan = invalid then m.plan = {}
        if m.tab = 3 then showPlan()
    end if
    if m.wall = invalid or m.pay <> invalid then return
    if res.ok and before <> invalid and fingerprint(before) <> fingerprint(m.plan)
        what = m.wall.what
        closePaywall()
        requestPlay(what)
    end if
end sub

sub showPlan()
    name = ""
    note = ""
    if m.plan <> invalid
        s = m.plan.subscription
        u = m.plan.upcoming
        if s = invalid
            name = "No active plan"
            note = "Choose a plan here and pay on your phone."
        else
            if s.plan <> invalid then name = textOf(s.plan.name) + " plan"
            if s.endsAt <> invalid
                if s.autoRenew = true then note = "Renews on " else note = "Watch until "
                note = note + shortDate(s.endsAt) + Chr(10)
            end if
            if u <> invalid and u.plan <> invalid
                note = note + textOf(u.plan.name)
                if u.startsAt <> invalid then note = note + " starts on " + shortDate(u.startsAt) else note = note + " starts next"
                note = note + Chr(10)
            end if
            if selfServe(s)
                note = note + "To cancel it, open the IMAXX app on your phone: My Space → Subscription"
            else
                note = note + "This plan was given by support. Contact support to change it."
            end if
        end if
    end if
    m.top.findNode("planName").text = name
    m.top.findNode("planNote").text = note
    fillAccountButtons()
end sub

' False for a plan given by support: it can't be changed here.
function selfServe(subscription as Object) as Boolean
    return subscription.source = "razorpay" or subscription.source = "trial"
end function

' "₹199 / month"
function planPrice(p as Object) as String
    unit = "month"
    if p.period = "quarterly" then unit = "3 months"
    if p.period = "yearly" then unit = "year"
    price = 0
    if p.price <> invalid then price = p.price
    return rupees(price) + " / " + unit
end function

' Picking plan [p] (invalid: choose on the phone): { order } for openPay, or { note } on why not.
function planOrder(p as Dynamic) as Object
    order = { "kind": "subscription" }
    if p <> invalid then order["planId"] = p.id
    if m.plan = invalid or m.plan.subscription = invalid then return { order: order }
    s = m.plan.subscription
    if not selfServe(s) then return { note: "Your plan was given by support. Contact support to change it." }
    waiting = (m.plan.upcoming <> invalid)
    if p <> invalid and s.plan <> invalid and s.plan.id = p.id
        if s.autoRenew = true or waiting then return { note: "You're already on this plan." }
        return { order: order }
    end if
    if waiting then return { note: "A plan change is already scheduled." }
    order["kind"] = "change"
    return { order: order }
end function

' "Subscribe, rent for ₹49 (48 h) or buy for ₹149"; "" when the API gave no options.
function waysToWatch(o as Object) as String
    ways = []
    if o.subscription = true then ways.Push("subscribe")
    if o.rent <> invalid and o.rent.price <> invalid
        way = "rent for " + rupees(o.rent.price)
        if o.rent.windowHours <> invalid then way = way + " (" + o.rent.windowHours.ToStr() + " h)"
        ways.Push(way)
    end if
    if o.buy <> invalid and o.buy.price <> invalid then ways.Push("buy for " + rupees(o.buy.price))
    if ways.Count() = 0 then return ""
    out = UCase(Left(ways[0], 1)) + Mid(ways[0], 2)
    for i = 1 to ways.Count() - 1
        if i = ways.Count() - 1 then out = out + " or " else out = out + ", "
        out = out + ways[i]
    end for
    return out
end function

' 402 PAYMENT_REQUIRED for [what] (see requestPlay): subscribe, rent or buy, each paid on the
' phone. Also closes by itself when the title was bought elsewhere (checkPaid).
sub openPaywall(what as Object, error as Object)
    clearSheets()
    options = {}
    if error.details <> invalid and error.details.options <> invalid then options = error.details.options
    t = title(what.id)
    ways = waysToWatch(options)
    buttons = []
    orders = []
    if options.subscription = true or ways = ""
        buttons.Push("Subscribe")
        orders.Push("subscribe")
    end if
    if options.rent <> invalid and options.rent.price <> invalid
        label = "Rent for " + rupees(options.rent.price)
        if options.rent.windowHours <> invalid then label = label + " · " + options.rent.windowHours.ToStr() + " h"
        buttons.Push(label)
        orders.Push("rent")
    end if
    if options.buy <> invalid and options.buy.price <> invalid
        buttons.Push("Buy for " + rupees(options.buy.price))
        orders.Push("buy")
    end if
    buttons.Push("Not now")
    orders.Push("close")
    m.wall = { what: what, from: m.area, ways: orders }
    if ways = "" then ways = error.message else ways = ways + " to watch " + t.title + "."
    m.top.findNode("wTitle").text = "Watch " + t.title
    m.top.findNode("wWhat").text = ways
    m.wButtons.buttons = buttons
    hidePages()
    showPaywall()
end sub

sub hidePages()
    m.top.findNode(m.pages[m.tab]).visible = false
    m.top.findNode("detailsPage").visible = false
    m.top.findNode("nav").visible = false
    m.backdrop.visible = false
end sub

sub showPaywall()
    m.top.findNode("paywallPage").visible = true
    m.area = "paywall"
    m.wButtons.setFocus(true)
    m.unlockTimer.control = "start"
    checkPaid()
end sub

sub checkPaid()
    if m.wall <> invalid then apiGet("plan", "/me/entitlements", {})
end sub

sub onPaywallButton()
    if m.wall = invalid then return
    way = m.wall.ways[m.wButtons.buttonSelected]
    if way = "close"
        closePaywall()
    else if way = "subscribe"
        payPlan(invalid)
    else if way <> invalid
        openPay({ "kind": way, "titleId": m.wall.what.id })
    end if
end sub

sub stopPaywall()
    if m.wall = invalid then return
    m.wall = invalid
    m.unlockTimer.control = "stop"
    m.top.findNode("paywallPage").visible = false
end sub

sub closePaywall()
    from = m.wall.from
    stopPaywall()
    if from = "details"
        m.area = "details"
        m.backdrop.visible = true
        m.top.findNode("detailsPage").visible = true
        m.dButtons.setFocus(true)
    else
        showPage()
    end if
end sub

' ---------- paying: a code for the phone, polled until it is paid ----------

' From the plans page or the paywall; [p] invalid: the plan is chosen on the phone.
sub payPlan(p as Dynamic)
    pick = planOrder(p)
    if pick.order <> invalid then openPay(pick.order) else toast(pick.note)
end sub

' [order]: the body of POST /checkout/qr, { kind, titleId, planId }.
sub openPay(order as Object)
    sheet = invalid
    if m.area = "sheet"
        sheet = topSheet()      ' the plans; Cancel goes back to them
        dropSheets()
    end if
    m.pay = { order: order, sheet: sheet, status: "pending", every: 3 }
    hidePages()
    m.unlockTimer.control = "stop"
    m.top.findNode("paywallPage").visible = false
    m.top.findNode("payPage").visible = true
    m.top.findNode("pItem").text = ""
    m.top.findNode("pWho").text = "Paying for " + m.session.name
    m.area = "pay"
    payButtons(["Cancel"])
    drawPay("Loading…")
    askPayCode()
end sub

sub payButtons(buttons as Object)
    if not sameList(m.pButtons.buttons, buttons) then m.pButtons.buttons = buttons
    if m.area = "pay" then m.pButtons.setFocus(true)
end sub

' The first code, or the one that replaces a code about to run out.
sub askPayCode()
    m.payTimer.control = "stop"
    m.paySeq = m.paySeq + 1
    apiSend("payCode", "POST", "/checkout/qr", m.pay.order, { seq: m.paySeq })
end sub

sub onPayCode(res as Object)
    if m.pay = invalid or res.request.seq <> m.paySeq
        if res.ok then cancelPayCode(res.data.code)     ' left meanwhile
        return
    end if
    if not res.ok
        ' A code still on screen works a little longer.
        if m.pay.code <> invalid then payIn(m.pay.every) else failPay(res.error.message)
        return
    end if
    if m.pay.code <> invalid then cancelPayCode(m.pay.code)
    d = res.data
    m.pay.code = d.code
    m.pay.status = "pending"
    m.pay.url = d.payUrl
    m.pay.link = d.payUrlComplete
    if d.interval <> invalid and d.interval > 0 then m.pay.every = d.interval
    seconds = 900
    if d.expiresIn <> invalid then seconds = d.expiresIn
    m.pay.until = CreateObject("roDateTime").AsSeconds() + seconds
    if d.item <> invalid then m.top.findNode("pItem").text = itemLine(d.item)
    drawPay("")
    drawQr(m.pay.link, "Scan to pay")
    payIn(m.pay.every)
end sub

sub payIn(seconds as Integer)
    m.payTimer.control = "stop"
    m.payTimer.duration = seconds
    m.payTimer.control = "start"
end sub

sub onPayTick()
    if m.pay = invalid then return
    if m.area <> "pay"
        payIn(m.pay.every)      ' under the maintenance page
    else if m.pay.status = "paid"
        finishPay()
    else if m.pay.code = invalid
        askPayCode()
    else
        apiGet("payStatus", "/checkout/qr/" + enc(m.pay.code), { seq: m.paySeq })
    end if
end sub

sub onPayStatus(res as Object)
    if m.pay = invalid or res.request.seq <> m.paySeq then return
    status = "expired"
    if res.ok
        status = res.data.status
    else if res.error.code <> "PAY_CODE_INVALID"
        if res.status = 0 or res.status = 429 or res.status >= 500 then payIn(m.pay.every) else failPay(res.error.message)
        return
    end if
    if status = "expired"
        m.pay.code = invalid
        askPayCode()
        return
    end if
    m.pay.status = status
    drawPay("")
    if status = "paid"
        m.pay.code = invalid
        hideQr()
        payButtons(["Continue"])
        apiGet("plan", "/me/entitlements", {})
        payIn(2)        ' long enough to read it
    else if status = "pending" and CreateObject("roDateTime").AsSeconds() > m.pay.until - 30
        askPayCode()    ' nobody scanned it: a fresh one before it runs out
    else
        payIn(m.pay.every)
    end if
end sub

' The texts of the page; [note] instead of the status while there is no code.
sub drawPay(note as String)
    lines = { pending: "Scan with your phone to pay", opened: "Continue on your phone…", paying: "Waiting for payment…", paid: "Payment received ✔" }
    how = ""
    code = ""
    if note = ""
        note = textOf(lines[m.pay.status])
        code = textOf(m.pay.code)
        how = "In the IMAXX app on your phone, go to My Space → Pay for a TV and enter this code"
        if isPublic(m.pay.url)
            page = CreateObject("roRegex", "^https?://(www\.)?", "i").Replace(m.pay.url, "")
            how = "Scan the QR code, or open " + page + " and enter this code"
        end if
    end if
    m.top.findNode("pHow").text = how
    m.top.findNode("pCode").text = code
    m.top.findNode("pStatus").text = note
end sub

sub failPay(message as String)
    m.payTimer.control = "stop"
    if m.pay.code <> invalid then cancelPayCode(m.pay.code)
    m.pay.code = invalid
    hideQr()
    drawPay(message)
    payButtons(["Try again", "Cancel"])
end sub

sub cancelPayCode(code as String)
    if m.session <> invalid then apiSend("payCancel", "DELETE", "/checkout/qr/" + enc(code), invalid, {})
end sub

' "Rent Demo Film for ₹49 · 48 hours", "Premium plan · ₹199 / month"
function itemLine(item as Object) as String
    if item.kind = "rent" or item.kind = "buy"
        t = item.title
        line = "Buy "
        if item.kind = "rent" then line = "Rent "
        if t = invalid then return line + "this title"
        line = line + textOf(t.title)
        if t.price <> invalid then line = line + " for " + rupees(t.price)
        if item.kind = "rent" and t.rentHours <> invalid then line = line + " · " + t.rentHours.ToStr() + " hours"
        return line
    end if
    p = item.plan
    if item.kind = "change"
        if p = invalid then return "Choose your new plan on your phone"
        return "Change to " + textOf(p.name) + " · " + planPrice(p)
    end if
    if p = invalid then return "Choose a plan on your phone"
    return textOf(p.name) + " plan · " + planPrice(p)
end function

sub onPayButton()
    if m.pay = invalid then return
    label = m.pButtons.buttons[m.pButtons.buttonSelected]
    if label = "Try again"
        payButtons(["Cancel"])
        drawPay("Loading…")
        askPayCode()
    else
        leavePay()
    end if
end sub

' The button or Back.
sub leavePay()
    if m.pay.status = "paid" then finishPay() else closePay()
end sub

' Paid: the title plays, or the account shows the new plan.
sub finishPay()
    stopPay()
    if m.wall <> invalid
        what = m.wall.what
        closePaywall()
        requestPlay(what)
    else
        showPage()
    end if
end sub

' Not paid: back to the paywall or the plans.
sub closePay()
    sheet = m.pay.sheet
    stopPay()
    if m.wall <> invalid
        showPaywall()
        return
    end if
    showPage()
    if sheet <> invalid then openSheet(sheet)
end sub

sub showPage()
    m.top.findNode("nav").visible = true
    showTab(m.tab)
    focusPage()
end sub

' Drops the payment page and its code, without touching the focus.
sub stopPay()
    if m.pay = invalid then return
    if m.pay.code <> invalid then cancelPayCode(m.pay.code)
    m.pay = invalid
    m.paySeq = m.paySeq + 1
    m.payTimer.control = "stop"
    hideQr()
    m.top.findNode("payPage").visible = false
end sub

' False while the backend still points its activate and pay pages at localhost.
function isPublic(url as Dynamic) as Boolean
    return url <> invalid and Instr(1, url, "localhost") = 0 and Instr(1, url, "127.0.0.1") = 0
end function

' One rectangle per run of dark modules. False when there is nothing to show.
function drawQr(url as Dynamic, caption as String) as Boolean
    hideQr()
    if not isPublic(url) then return false
    rows = QrMatrix(url)
    if rows = invalid then return false
    n = rows.Count()
    s = Int(400 / (n + 8))
    edge = Int((400 - n * s) / 2)
    modules = m.top.findNode("qrModules")
    for y = 0 to n - 1
        x = 0
        while x < n
            length = 0
            while x + length < n and rows[y][x + length] = 1
                length = length + 1
            end while
            if length > 0
                r = modules.CreateChild("Rectangle")
                r.color = "0x000000FF"
                r.translation = [edge + x * s, edge + y * s]
                r.width = length * s
                r.height = s
            end if
            x = x + length + 1
        end while
    end for
    m.top.findNode("qrCaption").text = caption
    m.top.findNode("qr").visible = true
    return true
end function

sub hideQr()
    modules = m.top.findNode("qrModules")
    modules.removeChildrenIndex(modules.getChildCount(), 0)
    m.top.findNode("qr").visible = false
end sub

' ---------- player ----------

' Main videos and trailers from the API are signed HLS; the Roku player has the audio and
' subtitle menus (* key) from the manifest. Bundled titles play an MP4 trailer. No DRM at launch.
sub play(t as Dynamic)
    if t = invalid then return
    if t.fromApi <> true
        if t.trailer <> invalid then startPlayer(mediaUrl(t.trailer), t.title, "mp4", 0)
        return
    end if
    if t.comingSoon = true
        toast(t.title + " is coming soon to IMAXX TV")
        return
    end if
    if t.type = "show"
        ' The episode to resume, else the first; the title page loads both.
        if t.resume <> invalid and t.resume.episodeId <> invalid
            playEpisode(t, { id: t.resume.episodeId, label: episodeLabel(t.resume.seasonNumber, t.resume.episodeNumber) })
        else if m.area = "details" and m.episodeRefs <> invalid and m.episodeRefs.Count() > 0
            playEpisode(t, m.episodeRefs[0])
        else if m.area <> "details"
            openDetails(t.id, m.rails)
        end if
        return
    end if
    playEpisode(t, invalid)
end sub

' [episode] = { id, label }; invalid for a movie.
sub playEpisode(t as Object, episode as Dynamic)
    if m.profile = invalid
        needSignIn()
        return
    end if
    requestPlay({ id: t.id, episode: episode, at: 0 })
end sub

sub requestPlay(what as Object)
    path = "/titles/" + enc(what.id) + "/play"
    if what.episode <> invalid then path = "/episodes/" + enc(what.episode.id) + "/play"
    m.playSeq = m.playSeq + 1
    apiGet("play", path, { what: what, seq: m.playSeq })
end sub

sub playTrailer(t as Object)
    m.playSeq = m.playSeq + 1
    apiGet("trailer", "/titles/" + enc(t.id) + "/trailer", { id: t.id, seq: m.playSeq })
end sub

sub onPlay(res as Object)
    what = res.request.what
    if res.request.seq = m.playSeq and m.sheetFrom = "player" then dropSheets()
    if not res.ok
        if res.request.seq = m.playSeq
            if m.area = "player" then closePlayer()
            if res.status = 402 and (m.area = "details" or m.area = "page" or m.area = "nav")
                openPaywall(what, res.error)
            else if res.error.code = "SCREEN_LIMIT_REACHED" and m.area <> "sheet"
                openScreenLimit(what, res.error)
            else
                toast(res.error.message)
            end if
        end if
        return
    end if
    d = res.data
    sid = d.sessionId
    if sid = invalid and d.session <> invalid then sid = d.session.id
    if res.request.seq <> m.playSeq
        endSession(sid)     ' the viewer moved on meanwhile
        return
    end if
    at = what.at
    if at = 0 and d.resume <> invalid and d.resume.positionSeconds <> invalid then at = d.resume.positionSeconds
    t = title(what.id)
    label = t.title
    if what.episode <> invalid then label = label + " · " + what.episode.label
    startPlayer(d.stream.hlsUrl, label, "hls", at)
    m.playing = { id: what.id, episode: what.episode, sessionId: sid, savedAt: 0, lastAt: at, markers: d.markers }
    if m.playing.markers = invalid then m.playing.markers = {}
    if d.nextEpisode <> invalid
        m.playing.nextEpisode = { id: d.nextEpisode.id, label: episodeLabel(d.nextEpisode.seasonNumber, d.nextEpisode.episodeNumber) }
    end if
    m.beatTimer.control = "stop"
    m.beatTimer.duration = 60
    if d.heartbeatIntervalSeconds <> invalid and d.heartbeatIntervalSeconds >= 5 then m.beatTimer.duration = d.heartbeatIntervalSeconds
    m.beatTimer.control = "start"
end sub

sub startPlayer(url as String, label as String, format as String, startAt as Integer)
    dropSheets()        ' a menu opened while the video was loading
    if m.area <> "player" then m.playReturnArea = m.area
    m.playing = invalid
    c = CreateObject("roSGNode", "ContentNode")
    c.url = url
    c.title = label
    c.streamFormat = format
    if startAt > 0 then c.playStart = startAt
    m.player.content = c
    m.player.visible = true
    m.player.control = "play"
    m.player.setFocus(true)
    m.area = "player"
end sub

sub closePlayer()
    m.playSeq = m.playSeq + 1
    if m.playing <> invalid
        saveProgress("watched")
        endSession(m.playing.sessionId)
        m.playing = invalid
    end if
    m.beatTimer.control = "stop"
    showOffer("")
    m.player.control = "stop"
    m.player.visible = false
    m.area = m.playReturnArea
    if m.area = "details"
        m.dButtons.setFocus(true)
    else
        focusPage()
    end if
end sub

' Every ~15 s while playing, and on pause and exit.
sub saveProgress(kind as String)
    if m.playing = invalid then return
    length = Int(m.player.duration)
    if length <= 0 then return
    m.playing.savedAt = m.playing.lastAt
    body = { "titleId": m.playing.id, "positionSeconds": Int(m.playing.lastAt), "durationSeconds": length }
    if m.playing.episode <> invalid then body["episodeId"] = m.playing.episode.id
    apiSend(kind, "PUT", "/me/progress", body, { id: m.playing.id })
end sub

sub endSession(sid as Dynamic)
    if sid <> invalid then apiSend("end", "DELETE", "/playback/sessions/" + enc(sid), invalid, {})
end sub

' Keeps the playback session alive, as often as the server asks (60 s).
sub onBeat()
    if m.playing <> invalid and m.playing.sessionId <> invalid
        apiSend("beat", "POST", "/playback/sessions/" + enc(m.playing.sessionId) + "/heartbeat", invalid, { sid: m.playing.sessionId })
    end if
end sub

' 410 SESSION_ENDED (paused too long, or stopped from another device): play again.
sub onBeatAnswer(res as Object)
    if res.ok or res.status <> 410 or m.playing = invalid then return
    if m.playing.sessionId <> res.request.sid then return
    m.playing.sessionId = invalid
    replay()
end sub

' A new link and session for the same video, from the same second.
sub replay()
    old = m.playing
    m.playing = invalid
    endSession(old.sessionId)
    requestPlay({ id: old.id, episode: old.episode, at: Int(old.lastAt) })
end sub

' ▲ in the player: "intro" between the intro markers, "next" in the credits (or the last 20 s
' without a marker), "" otherwise.
function offered() as String
    if m.playing = invalid or m.player.duration <= 0 then return ""
    at = m.player.position
    k = m.playing.markers
    from = 0
    if k.introStartSeconds <> invalid then from = k.introStartSeconds
    if k.introEndSeconds <> invalid and at >= from and at < k.introEndSeconds - 1 then return "intro"
    if m.playing.nextEpisode = invalid then return ""
    if k.creditsStartSeconds <> invalid and k.creditsStartSeconds > 0
        if at >= k.creditsStartSeconds then return "next"
    else if m.player.duration > 120 and m.player.duration - at <= 20
        return "next"
    end if
    return ""
end function

sub showOffer(what as String)
    m.top.findNode("offer").visible = (what <> "")
    if what = "intro" then m.top.findNode("offerLabel").text = "▲  Skip intro"
    if what = "next" then m.top.findNode("offerLabel").text = "▲  Next: " + m.playing.nextEpisode.label
end sub

sub playNext()
    if m.playing = invalid or m.playing.nextEpisode = invalid then return
    old = m.playing
    saveProgress("progress")
    m.playing = invalid
    showOffer("")
    m.player.control = "pause"
    endSession(old.sessionId)
    requestPlay({ id: old.id, episode: old.nextEpisode, at: 0 })
end sub

' The position is saved: refresh Resume on the title page, or the home's continue watching.
sub onWatched(res as Object)
    t = title(res.request.id)
    if m.area = "details" and t <> invalid and m.detailsId = t.id
        apiGet("title", "/titles/" + enc(t.slug), { id: t.id })
    else if m.area = "page" and m.tab = 0
        loadHome()
    end if
end sub

sub onPlayerPosition()
    if m.playing = invalid or m.player.position <= 0 then return
    m.playing.lastAt = m.player.position
    showOffer(offered())
    if Abs(m.playing.lastAt - m.playing.savedAt) >= 15 then saveProgress("progress")
end sub

sub onPlayerState()
    state = m.player.state
    if state = "paused" then saveProgress("progress")
    if state = "finished"
        if m.autoplay and m.playing <> invalid and m.playing.nextEpisode <> invalid then playNext() else closePlayer()
    end if
    if state = "error"
        ' Signed links expire: ask for one new link, at most once a minute.
        clock = CreateObject("roDateTime").AsSeconds()
        if m.playing <> invalid and clock - m.reloadedAt > 60
            m.reloadedAt = clock
            replay()
        else
            closePlayer()
            toast("This video could not be played.")
        end if
    end if
end sub

' ---------- keys (only keys the focused node didn't handle reach here) ----------

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false

    if m.area = "sheet"
        s = topSheet()
        if key = "back"
            if m.gate then return false     ' leaves the channel
            popSheet()
        else if key = "options" and s.query <> invalid
            openFilter()
        end if
        return true
    end if

    if m.area = "player"
        if key = "back"
            closePlayer()
            return true
        end if
        if key = "up" and offered() = "intro"
            m.player.seek = m.playing.markers.introEndSeconds
            return true
        end if
        if key = "up" and offered() = "next"
            playNext()
            return true
        end if
        if key = "down"
            openPlayerMenu()
            return true
        end if
        return false
    end if

    if m.area = "paywall"
        if key = "back" then closePaywall()
        return true
    end if

    if m.area = "pay"
        if key = "back" then leavePay()
        return true
    end if

    if m.area = "pin"
        if key = "back" then openProfiles()
        return true
    end if

    if m.area = "profiles"
        if key = "OK" and m.profileList.content.getChildCount() = 0
            openProfiles()
            return true
        end if
        if key = "back" and m.profile <> invalid
            closeOverlays()
            showTab(0)
            focusPage()
            return true
        end if
        return key <> "back"    ' back without a profile leaves the channel
    end if

    if m.area = "details"
        if key = "back"
            m.playSeq = m.playSeq + 1
            if not backToSheets() then closeDetails()
            return true
        end if
        if key = "right" and m.episodes.visible and not m.episodes.hasFocus()
            m.episodes.setFocus(true)
            return true
        end if
        if key = "left" and m.episodes.hasFocus()
            m.dButtons.setFocus(true)
            return true
        end if
        return false
    end if

    if m.area = "nav"
        if key = "left" and m.navIndex > 0
            m.navIndex = m.navIndex - 1
            showTab(m.navIndex)
        else if key = "right" and m.navIndex < m.tabNames.Count() - 1
            m.navIndex = m.navIndex + 1
            showTab(m.navIndex)
        else if key = "down" or key = "OK"
            focusPage()
        else if key = "back"
            if m.tab = 0 then return false   ' exits the channel
            m.navIndex = 0
            showTab(0)
        end if
        return true
    end if

    ' page
    if key = "options" and m.tab = 0
        openMenu()
        return true
    end if
    if key = "options" and m.tab = 3
        openHelp()
        return true
    end if
    if key = "play" and m.tab = 0
        id = focusedId(m.rails)
        if id <> invalid then play(title(id))
        return true
    end if
    if key = "OK" and m.tab = 3 and m.session = invalid
        startSignIn()
        return true
    end if
    if key = "right" and m.tab = 1 and m.keyboard.isInFocusChain()
        m.searchGrid.setFocus(true)
        return true
    end if
    if key = "left" and m.tab = 1 and m.searchGrid.hasFocus()
        m.keyboard.setFocus(true)
        return true
    end if
    if key = "up" or key = "back"
        focusNav()
        return true
    end if
    return false
end function
