' Pages above everything else, the player too: maintenance / update, screen limit, rating,
' problem reports, browse grid, people, notifications, help and legal pages (APP_API.md).
' A sheet: { id, title, note, rows: [{ label, side, act, ... }] | grid: [title ids] | text, at }.
' OK on a row runs onSheetSelect's branch for its `act`. Mirrors lib/ui/tv/screens.

sub initSheets()
    m.sheets = []           ' open sheets; the last one is on screen
    m.sheetSeq = 0
    m.sheetFrom = "page"    ' the area under the sheets
    m.trail = []            ' what to go back to from a title that was opened on a sheet
    m.gate = false          ' maintenance or a forced update: covers everything, Back leaves
    m.menus = []            ' browse menu: categories, then genres
    m.unread = 0
    m.config = {}
    m.reason = ""           ' why the sign-in ended, shown with the next code
    m.autoplay = true       ' next episode by itself (saved in the registry)
    m.sheetList = m.top.findNode("sheetList")
    m.sheetGrid = m.top.findNode("sheetGrid")
    m.sheetText = m.top.findNode("sheetText")
    m.sheetList.observeField("itemSelected", "onSheetSelect")
    m.sheetList.observeField("itemFocused", "onSheetFocus")
    m.sheetGrid.observeField("itemSelected", "onSheetGridSelect")
    m.sheetGrid.observeField("itemFocused", "onSheetGridFocus")
    loadConfig()
end sub

function newSheet(name as String, note as String) as Object
    m.sheetSeq = m.sheetSeq + 1
    return { id: m.sheetSeq, title: name, note: note, rows: [], at: 0 }
end function

sub openSheet(s as Object)
    if m.sheets.Count() = 0 and m.area <> "sheet" then m.sheetFrom = m.area
    m.sheets.Push(s)
    drawSheet()
end sub

function topSheet() as Dynamic
    if m.sheets.Count() = 0 then return invalid
    return m.sheets[m.sheets.Count() - 1]
end function

function sheetById(id as Dynamic) as Dynamic
    for each s in m.sheets
        if s.id = id then return s
    end for
    return invalid
end function

sub redrawSheet(s as Object)
    if topSheet() <> invalid and topSheet().id = s.id then drawSheet()
end sub

sub drawSheet()
    s = topSheet()
    if s = invalid then return
    m.area = "sheet"
    m.top.findNode("sheetTitle").text = s.title
    m.top.findNode("sheetNote").text = s.note
    m.top.findNode("sheetSide").text = ""
    m.sheetList.visible = false
    m.sheetGrid.visible = false
    m.sheetText.visible = false
    m.top.findNode("sheet").visible = true
    at = s.at
    if s.text <> invalid
        m.sheetText.text = s.text
        m.sheetText.visible = true
        m.sheetText.setFocus(true)
    else if s.grid <> invalid
        root = CreateObject("roSGNode", "ContentNode")
        for each id in s.grid
            makeItem(root, title(id), true)
        end for
        m.sheetGrid.content = root
        m.sheetGrid.visible = true
        m.sheetGrid.setFocus(true)
        if at < s.grid.Count() then m.sheetGrid.jumpToItem = at
    else
        root = CreateObject("roSGNode", "ContentNode")
        for each r in s.rows
            root.CreateChild("ContentNode").title = r.label
        end for
        m.sheetList.content = root
        m.sheetList.visible = true
        m.sheetList.setFocus(true)
        if at < s.rows.Count() then m.sheetList.jumpToItem = at
        if s.rows.Count() > 0 then showSide(s, at)
    end if
end sub

sub showSide(s as Object, i as Integer)
    side = ""
    if i >= 0 and i < s.rows.Count() and s.rows[i].side <> invalid then side = s.rows[i].side
    m.top.findNode("sheetSide").text = side
end sub

sub onSheetFocus()
    s = topSheet()
    if s = invalid or s.grid <> invalid or m.area <> "sheet" then return
    s.at = m.sheetList.itemFocused
    showSide(s, s.at)
end sub

' Closes the sheet on screen; the one below, or what was under them, gets the focus.
sub popSheet()
    if m.sheets.Count() > 0 then m.sheets.Pop()
    if m.sheets.Count() > 0
        drawSheet()
        return
    end if
    m.gate = false
    m.top.findNode("sheet").visible = false
    m.area = m.sheetFrom
    if m.area = "details"
        m.dButtons.setFocus(true)
    else if m.area = "player"
        m.player.setFocus(true)
        m.player.control = "resume"
    else if m.area = "profiles"
        openProfiles()
    else if m.area = "paywall"
        m.wButtons.setFocus(true)
    else if m.area = "pay"
        m.pButtons.setFocus(true)
    else if m.area = "pin"
        m.pinPad.setFocus(true)
    else
        focusPage()
    end if
end sub

' Drops every sheet without touching the focus (sign-out, profiles, paywall).
sub clearSheets()
    if m.gate then return
    dropSheets()
    m.trail = []
end sub

' Closes the open sheets but keeps the way back from the title page.
sub dropSheets()
    if m.gate or m.area <> "sheet" then return
    m.sheets = []
    m.top.findNode("sheet").visible = false
    m.area = m.sheetFrom
end sub

sub onSheetSelect()
    s = topSheet()
    if s = invalid then return
    r = s.rows[m.sheetList.itemSelected]
    if r = invalid or r.act = invalid then return
    act = r.act
    if act = "close" then popSheet()
    if act = "config" then loadConfig()
    if act = "retry" then loadSheet(s)
    if act = "release"
        apiSend("release", "DELETE", "/playback/devices/" + enc(r.id), invalid, { sheet: s.id, what: s.what })
    end if
    if act = "play"
        popSheet()
        requestPlay(s.what)
    end if
    if act = "rate" then openRating(title(r.id))
    if act = "stars" then sendRating(title(r.id), r.stars)
    if act = "report" then openReport(r.id, r.episodeId, r.name)
    if act = "reason" then sendReport(s, r.reason)
    if act = "nextEpisode"
        popSheet()
        playNext()
    end if
    if act = "similar" then openSimilar(r.id)
    if act = "person" then openPerson(r.id, r.label)
    if act = "browse" then openBrowse(r.label, r.query)
    if act = "filter"
        popSheet()
        b = topSheet()
        if b <> invalid and b.query <> invalid
            if r.kind <> invalid then b.kind = r.kind
            if r.sort <> invalid then b.sort = r.sort
            b.grid = []
            b.at = 0
            b.page = 0
            loadSheet(b)
        end if
    end if
    if act = "notice" then openNotice(s, r)
    if act = "readAll" then apiSend("readAll", "POST", "/me/notifications/read-all", invalid, { sheet: s.id })
    if act = "page" then openText(r.id, r.label)
    if act = "plan" then payPlan(r.plan)
end sub

sub onSheetGridSelect()
    s = topSheet()
    if s = invalid or s.grid = invalid then return
    s.at = m.sheetGrid.itemSelected
    openFromSheet(s.grid[s.at])
end sub

sub onSheetGridFocus()
    s = topSheet()
    if s = invalid or s.grid = invalid or m.area <> "sheet" then return
    s.at = m.sheetGrid.itemFocused
    if s.more = true and s.loading <> true and s.at >= s.grid.Count() - 14 then loadSheet(s)
end sub

' A title from a sheet: Back returns to the sheet, and to the title under it.
sub openFromSheet(id as Dynamic)
    if id = invalid then return
    under = invalid
    if m.sheetFrom = "details" then under = m.detailsId
    m.trail.Push({ under: under, returnFocus: m.returnFocus, sheets: m.sheets })
    m.sheets = []
    m.top.findNode("sheet").visible = false
    m.area = m.sheetFrom
    openDetails(id, m.returnFocus)
end sub

' True when Back on the title page went back to sheets.
function backToSheets() as Boolean
    if m.trail.Count() = 0 then return false
    was = m.trail.Pop()
    if was.under <> invalid
        openDetails(was.under, was.returnFocus)
    else
        m.returnFocus = was.returnFocus
        hideDetails()
    end if
    m.sheetFrom = m.area
    m.sheets = was.sheets
    drawSheet()
    return true
end function

' ---------- loading ----------

' Asks for the sheet's data (s.path); onSheetData fills it.
sub loadSheet(s as Object)
    path = s.path
    if s.query <> invalid
        path = "/browse?limit=28&page=" + (s.page + 1).ToStr() + "&sort=" + s.sort + "&" + s.query
        if s.kind <> "" then path = path + "&type=" + s.kind
    end if
    m.loadSeq = m.sheetSeq + 1
    m.sheetSeq = m.loadSeq
    s.load = m.loadSeq      ' an answer to an older filter is dropped
    s.loading = true
    if s.query = invalid or s.page = 0 then s.rows = [{ label: "Loading…" }]
    if s.grid = invalid or s.grid.Count() = 0 then redrawSheet(s)
    apiGet("sheet", path, { sheet: s.id, load: s.load })
end sub

sub onSheetData(res as Object)
    s = sheetById(res.request.sheet)
    if s = invalid or s.load <> res.request.load then return
    s.loading = false
    if not res.ok
        if s.grid <> invalid and s.grid.Count() > 0
            toast(res.error.message)
            return
        end if
        s.failedGrid = (s.grid <> invalid)
        s.grid = invalid
        s.rows = [{ label: "Try again", act: "retry", side: res.error.message }, { label: "Close", act: "close" }]
        redrawSheet(s)
        return
    end if
    s.rows = []
    if s.of = "browse" then fillBrowse(s, res.data)
    if s.of = "similar" then fillPerson(s, { titles: res.data })
    if s.of = "person" then fillPerson(s, res.data)
    if s.of = "inbox" then fillInbox(s, res.data)
    if s.of = "plans" then fillPlans(s, res.data)
    if s.of = "help" then fillHelp(s, res.data)
    if s.of = "text" then s.text = plainText(res.data.body)
    if s.of <> "browse" or s.page = 1 then redrawSheet(s)
end sub

' ---------- maintenance, forced update ----------

sub loadConfig()
    apiGet("config", "/app/config?platform=roku&version=" + AppVersion(), {})
end sub

function AppVersion() as String
    return "1.0.0"
end function

sub onConfig(res as Object)
    if not res.ok or res.data = invalid then return
    m.config = res.data
    c = m.config
    if c.maintenance <> invalid and c.maintenance.enabled = true
        cover("We'll be back soon", textOf(c.maintenance.message))
    else if c.update <> invalid and c.update.required = true
        cover("Update IMAXX TV", "This version no longer works. Update the IMAXX TV channel: press Home, highlight it, press ✱ and choose Check for updates.")
    else if m.gate
        popSheet()
        if m.session <> invalid and m.profile = invalid then openProfiles() else loadHome()
    end if
end sub

sub cover(name as String, text as String)
    if text = "" then text = "IMAXX TV is being updated. Please try again in a little while."
    if m.gate
        s = topSheet()
        if s.title = name and s.note = text then return
        s.title = name
        s.note = text
        drawSheet()
        return
    end if
    if m.area = "player" or (m.area = "sheet" and m.sheetFrom = "player")
        clearSheets()
        closePlayer()
    end if
    clearSheets()
    m.gate = true
    s = newSheet(name, text)
    s.rows = [{ label: "Try again", act: "config" }]
    openSheet(s)
end sub

' ---------- screen limit ----------

sub openScreenLimit(what as Object, error as Object)
    s = newSheet("Too many screens", "Your plan's screens are all in use. Stop one to watch here.")
    s.what = what
    if error.details <> invalid and error.details.activeDevices <> invalid
        for each d in error.details.activeDevices
            id = d.deviceId
            if id = invalid then id = d.id
            name = d.deviceName
            if name = invalid then name = d.name
            if name = invalid then name = d.platform
            if name = invalid then name = "device"
            side = ""
            if type(d.title) = "roAssociativeArray" then side = textOf(d.title.title)
            if type(d.title) = "roString" or type(d.title) = "String" then side = d.title
            if id <> invalid then s.rows.Push({ label: "Stop " + name, side: side, act: "release", id: id })
        end for
    end if
    s.rows.Push({ label: "Try again", act: "play" })
    s.rows.Push({ label: "Not now", act: "close" })
    openSheet(s)
end sub

sub onReleased(res as Object)
    if not res.ok
        toast(res.error.message)
        return
    end if
    if sheetById(res.request.sheet) = invalid then return
    popSheet()
    requestPlay(res.request.what)
end sub

' ---------- title: more, rating, report ----------

' The title page's "More": rating, report, cast & crew, categories.
sub openMore(t as Object)
    s = newSheet(t.title, scoreText(t))
    name = "Rate this title"
    if t.myReview <> invalid then name = "Rated " + t.myReview.rating.ToStr() + "/5"
    s.rows.Push({ label: name, act: "rate", id: t.id })
    s.rows.Push({ label: "Report a problem", act: "report", id: t.id, name: t.title })
    s.rows.Push({ label: "More like this", act: "similar", id: t.id })
    if t.people <> invalid
        for each p in t.people
            s.rows.Push({ label: p.name, side: "Cast & crew", act: "person", id: p.id })
        end for
    end if
    if t.categories <> invalid
        for each c in t.categories
            s.rows.Push({ label: c.name, side: "Category", act: "browse", query: "category=" + enc(c.slug) })
        end for
    end if
    openSheet(s)
end sub

' "★ 4.3 (8)"; "" before the first rating.
function scoreText(t as Object) as String
    if t.score = invalid or t.score.average = invalid or t.score.count = invalid or t.score.count = 0 then return ""
    tenths = Int(t.score.average * 10 + 0.5)
    return "★ " + Int(tenths / 10).ToStr() + "." + (tenths mod 10).ToStr() + " (" + t.score.count.ToStr() + ")"
end function

sub openRating(t as Object)
    if m.profile = invalid
        clearSheets()
        needSignIn()
        return
    end if
    s = newSheet("Rate " + t.title, "To write a review, use the IMAXX app on your phone.")
    for n = 5 to 1 step -1
        s.rows.Push({ label: String(n, "★") + String(5 - n, "☆"), act: "stars", stars: n, id: t.id })
    end for
    if t.myReview <> invalid
        s.at = 5 - t.myReview.rating
        s.rows.Push({ label: "Remove my rating", act: "stars", stars: 0, id: t.id })
    end if
    openSheet(s)
end sub

' [stars] 0 removes. The text of a review written on the phone is sent along, so it stays.
sub sendRating(t as Object, stars as Integer)
    path = "/titles/" + enc(t.id) + "/review"
    if stars = 0
        apiSend("rated", "DELETE", path, invalid, { id: t.id, stars: 0 })
        return
    end if
    body = { "rating": stars }
    if t.myReview <> invalid and t.myReview.body <> invalid then body["body"] = t.myReview.body
    apiSend("rated", "PUT", path, body, { id: t.id, stars: stars })
end sub

sub onRated(res as Object)
    t = title(res.request.id)
    if t = invalid then return
    if not res.ok
        toast(res.error.message)
        return
    end if
    if res.data.summary <> invalid then t.score = res.data.summary
    if res.request.stars = 0
        t.myReview = invalid
        toast("Rating removed")
    else
        t.myReview = res.data.review
        if t.myReview = invalid then t.myReview = { rating: res.request.stars }
        toast("Thanks for rating")
    end if
    ' The rating page and the "More" page under it.
    if m.area = "sheet"
        popSheet()
        if m.area = "sheet" then popSheet()
    end if
    if m.area = "details" and m.detailsId = t.id then fillDetails(t)
end sub

sub openReport(titleId as String, episodeId as Dynamic, name as String)
    if m.profile = invalid
        clearSheets()
        needSignIn()
        return
    end if
    s = newSheet("Report a problem", name)
    s.titleId = titleId
    s.episodeId = episodeId
    reasons = [
        ["not_playing", "It doesn't play"], ["buffering", "It keeps buffering"], ["audio_out_of_sync", "Sound is out of sync"],
        ["wrong_subtitles", "Subtitles are wrong"], ["wrong_audio_language", "Wrong audio language"], ["poor_quality", "Poor picture quality"],
        ["inappropriate_content", "Inappropriate content"], ["wrong_information", "Wrong title information"], ["other", "Something else"]
    ]
    for each r in reasons
        s.rows.Push({ label: r[1], act: "reason", reason: r[0] })
    end for
    openSheet(s)
end sub

sub sendReport(s as Object, reason as String)
    body = { "titleId": s.titleId, "reason": reason }
    if s.episodeId <> invalid then body["episodeId"] = s.episodeId
    apiSend("reported", "POST", "/reports", body, { sheet: s.id })
end sub

sub onReported(res as Object)
    if not res.ok
        toast(res.error.message)
        return
    end if
    toast("Thanks, we'll look into it.")
    s = topSheet()
    if s <> invalid and s.id = res.request.sheet then popSheet()
end sub

' ↓ in the player.
sub openPlayerMenu()
    if m.playing = invalid then return
    m.player.control = "pause"      ' popSheet goes on
    t = title(m.playing.id)
    s = newSheet(t.title, "")
    ep = invalid
    if m.playing.episode <> invalid
        ep = m.playing.episode.id
        s.note = m.playing.episode.label
    end if
    if m.playing.nextEpisode <> invalid then s.rows.Push({ label: "Next episode", side: m.playing.nextEpisode.label, act: "nextEpisode" })
    s.rows.Push({ label: "Report a problem", act: "report", id: t.id, episodeId: ep, name: t.title })
    s.rows.Push({ label: "Back to the video", act: "close" })
    openSheet(s)
end sub

' ---------- browse and people ----------

sub loadMenus()
    if m.menusAsked = true then return
    m.menusAsked = true
    apiGet("menu", "/categories", { of: "category" })
    apiGet("menu", "/genres", { of: "genre" })
end sub

sub onMenu(res as Object)
    if not res.ok or res.data = invalid then return
    rows = []
    for each c in res.data
        rows.Push({ label: c.name, act: "browse", query: res.request.of + "=" + enc(c.slug) })
    end for
    if res.request.of = "category"
        rows.Append(m.menus)
        m.menus = rows
    else
        m.menus.Append(rows)
    end if
end sub

sub openMenu()
    if m.menus.Count() = 0 then return
    s = newSheet("Browse", "Categories and genres")
    s.rows = m.menus
    openSheet(s)
end sub

sub openBrowse(name as String, query as String)
    s = newSheet(name, "")
    s.of = "browse"
    s.query = query
    s.kind = ""
    s.sort = "newest"
    s.page = 0
    openSheet(s)
    loadSheet(s)
end sub

sub fillBrowse(s as Object, data as Object)
    fresh = (s.grid = invalid or s.grid.Count() = 0)
    if fresh then s.grid = []
    before = s.grid.Count()
    known = {}
    for each id in s.grid
        known[id] = true
    end for
    if data.items <> invalid
        for each c in data.items
            id = fromCard(c).id
            if known[id] <> true then s.grid.Push(id)
        end for
    end if
    s.page = s.page + 1
    s.more = (data.total <> invalid and s.page * 28 < data.total)
    kinds = { movie: "Movies", series: "Shows" }
    sorts = { newest: "Newest", release: "Release date", title: "A to Z" }
    kind = kinds[s.kind]
    if kind = invalid then kind = "Movies & shows"
    s.note = kind + "   ·   " + sorts[s.sort] + "   ·   ✱  sort and filter"
    if s.grid.Count() = 0
        s.grid = invalid
        s.rows = [{ label: "No titles here yet", act: "close" }]
    end if
    ' Later pages are added to the grid on screen, so it keeps its place.
    t = topSheet()
    if not fresh and t <> invalid and t.id = s.id and m.sheetGrid.content <> invalid
        for i = before to s.grid.Count() - 1
            makeItem(m.sheetGrid.content, title(s.grid[i]), true)
        end for
    end if
end sub

sub openFilter()
    s = newSheet("Sort and filter", "")
    s.rows = [
        { label: "Movies & shows", act: "filter", kind: "" }, { label: "Only movies", act: "filter", kind: "movie" },
        { label: "Only shows", act: "filter", kind: "series" }, { label: "Newest first", act: "filter", sort: "newest" },
        { label: "By release date", act: "filter", sort: "release" }, { label: "A to Z", act: "filter", sort: "title" }
    ]
    openSheet(s)
end sub

sub openSimilar(id as String)
    s = newSheet("More like this", "")
    s.of = "similar"
    s.path = "/titles/" + enc(id) + "/similar"
    openSheet(s)
    loadSheet(s)
end sub

sub openPerson(id as String, name as String)
    s = newSheet(name, "")
    s.of = "person"
    s.path = "/people/" + enc(id)
    openSheet(s)
    loadSheet(s)
end sub

sub fillPerson(s as Object, data as Object)
    if data.name <> invalid then s.title = data.name
    s.note = textOf(data.bio)
    ids = []
    if data.titles <> invalid
        for each c in data.titles
            ids.Push(fromCard(c).id)
        end for
    end if
    if ids.Count() > 0 then s.grid = ids else s.rows = [{ label: "No titles here yet", act: "close" }]
end sub

' ---------- notifications ----------

sub openInbox()
    s = newSheet("Notifications", "")
    s.of = "inbox"
    s.path = "/me/notifications?limit=50"
    openSheet(s)
    loadSheet(s)
end sub

sub loadUnread()
    if m.profile <> invalid then apiGet("unread", "/me/notifications?limit=1", {})
end sub

sub onUnread(res as Object)
    if not res.ok or res.data.unread = invalid then return
    m.unread = res.data.unread
    fillAccountButtons()
end sub

sub fillInbox(s as Object, data as Object)
    m.unread = 0
    if data.unread <> invalid then m.unread = data.unread
    if data.items <> invalid
        for each n in data.items
            mark = ""
            if n.read <> true then mark = "●  "
            s.rows.Push({ label: mark + textOf(n.title), name: textOf(n.title), side: textOf(n.body), act: "notice", id: n.id, read: n.read, link: n.deepLink })
        end for
    end if
    if s.rows.Count() = 0
        s.rows.Push({ label: "Nothing new", act: "close" })
    else if m.unread > 0
        s.rows.Push({ label: "Mark all as read", act: "readAll" })
    end if
end sub

sub openNotice(s as Object, r as Object)
    if r.read <> true
        r.read = true
        r.label = r.name
        if m.unread > 0 then m.unread = m.unread - 1
        apiSend("read", "POST", "/me/notifications/" + enc(r.id) + "/read", invalid, {})
        drawSheet()
    end if
    if r.link = invalid or r.link.value = invalid or r.link.value = "" then return
    if r.link.type = "title"
        apiGet("link", "/titles/" + enc(r.link.value), { sheet: s.id })
    else
        toast("Open the IMAXX app on your phone to continue.")
    end if
end sub

sub onNoticeTitle(res as Object)
    if sheetById(res.request.sheet) = invalid then return
    if res.ok then openFromSheet(fromCard(res.data).id) else toast(res.error.message)
end sub

sub onReadAll(res as Object)
    if not res.ok
        toast(res.error.message)
        return
    end if
    m.unread = 0
    s = sheetById(res.request.sheet)
    if s <> invalid
        s.at = 0
        loadSheet(s)
    end if
end sub

' ---------- plans ----------

' Every plan, or "choose on my phone"; OK opens the payment page (payPlan).
sub openPlans()
    name = "Choose a plan"
    if m.plan <> invalid and m.plan.subscription <> invalid then name = "Change plan"
    s = newSheet(name, "You pay on your phone. One plan works on every device. Prices include GST.")
    s.of = "plans"
    s.path = "/plans"
    openSheet(s)
    loadSheet(s)
end sub

sub fillPlans(s as Object, plans as Dynamic)
    s.rows.Push({ label: "Choose on my phone", side: "Compare plans and enter a coupon there", act: "plan" })
    if plans = invalid then return
    mine = ""
    if m.plan <> invalid and m.plan.subscription <> invalid and m.plan.subscription.plan <> invalid then mine = textOf(m.plan.subscription.plan.id)
    for each p in plans
        about = []
        if p.id = mine then about.Push("Your plan")
        if p.maxQuality <> invalid then about.Push("Up to " + p.maxQuality + " video")
        if p.maxScreens <> invalid
            screens = " screens at a time"
            if p.maxScreens = 1 then screens = " screen at a time"
            about.Push(p.maxScreens.ToStr() + screens)
        end if
        if p.hasAds = true then about.Push("With ads") else about.Push("No ads")
        if p.features <> invalid then about.Append(p.features)
        s.rows.Push({ label: textOf(p.name) + "   ·   " + planPrice(p), side: about.Join(Chr(10)), act: "plan", plan: p })
    end for
end sub

' ---------- help ----------

' FAQs (the answer shows next to the question), how to reach support, legal pages.
' Writing to support happens on the phone.
sub openHelp()
    note = ""
    c = m.config.support
    if c <> invalid
        for each part in [["Email", c.email], ["Phone", c.phone], ["WhatsApp", c.whatsapp], ["Hours", c.hours]]
            if textOf(part[1]) <> "" then note = note + part[0] + ": " + part[1] + "      "
        end for
    end if
    if note <> "" then note = note + Chr(10)
    note = note + "To write to us, open the IMAXX app on your phone: My Space → Help & Support" + Chr(10) + "IMAXX TV " + AppVersion()
    u = m.config.update
    if u <> invalid and u.available = true then note = note + "   ·   version " + textOf(u.latestVersion) + " is available"
    s = newSheet("Help & Support", note)
    s.of = "help"
    s.path = "/faqs"
    openSheet(s)
    loadSheet(s)
end sub

sub fillHelp(s as Object, groups as Dynamic)
    if groups <> invalid
        for each g in groups
            if g.items <> invalid
                for each q in g.items
                    s.rows.Push({ label: q.question, side: q.question + Chr(10) + Chr(10) + q.answer })
                end for
            end if
        end for
    end if
    if m.config.pages <> invalid
        for each p in m.config.pages
            s.rows.Push({ label: p.title, act: "page", id: p.slug })
        end for
    end if
    s.rows.Push({ label: "Close", act: "close" })
end sub

sub openText(slug as String, name as String)
    s = newSheet(name, "")
    s.of = "text"
    s.path = "/pages/" + enc(slug)
    openSheet(s)
    loadSheet(s)
end sub

' Markdown → text: ScrollableText has no styles.
function plainText(body as Dynamic) as String
    text = textOf(body)
    text = CreateObject("roRegex", "^#{1,6}\s+", "m").ReplaceAll(text, "")
    text = CreateObject("roRegex", "^\s*[-*+]\s+", "m").ReplaceAll(text, "• ")
    text = CreateObject("roRegex", "\[([^\]]+)\]\(([^)]+)\)", "").ReplaceAll(text, "\1 (\2)")
    return CreateObject("roRegex", "\*\*|__", "").ReplaceAll(text, "")
end function
