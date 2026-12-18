' IMAXX for Roku — scene logic: catalogue, pages, focus, keys.
' Catalogue: pkg:/source/catalog.json (shared/catalog.json, copied by tool/sync_tv_assets.sh).
' Media (art + trailers): MediaBase() from source/config.brs.

sub init()
    m.catalog = ParseJson(ReadAsciiFile("pkg:/source/catalog.json"))
    m.tabNames = ["Home", "Search", "My Space", "Account"]
    m.pages = ["homePage", "searchPage", "mylistPage", "accountPage"]
    m.tab = 0
    m.area = "page"      ' nav | page | details | player
    m.navIndex = 0
    m.detailsId = invalid
    m.returnFocus = invalid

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
end sub

' ---------- data ----------

function title(id as String) as Object
    return m.catalog.titles[id]
end function

function mediaUrl(path as Dynamic) as String
    if path = invalid then return ""
    return MediaBase() + path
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
    m.top.findNode("heroMeta").text = t.year.ToStr() + "   " + t.rating + "   " + t.duration + "   " + genres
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
    q = LCase(m.keyboard.text)
    root = CreateObject("roSGNode", "ContentNode")
    for each id in m.catalog.titles
        t = m.catalog.titles[id]
        if matches(t, q) then makeItem(root, t, true)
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
    m.backdrop.uri = mediaUrl(t.landscapeArt)

    m.top.findNode("dKicker").visible = (t.original = true)
    m.top.findNode("dTitle").text = t.title
    m.top.findNode("dMeta").text = t.year.ToStr() + "   " + t.rating + "   " + t.duration + "   " + t.language
    m.top.findNode("dSynopsis").text = t.synopsis
    cast = "Starring: "
    for i = 0 to t.starring.Count() - 1
        if i > 0 then cast = cast + ", "
        cast = cast + t.starring[i]
    end for
    if t.director <> invalid then cast = cast + Chr(10) + "Director: " + t.director
    m.top.findNode("dCast").text = cast

    buttons = []
    m.detailButtons = []
    if t.trailer <> invalid
        if t.progress > 0 then buttons.Push("Resume") else buttons.Push("Play Trailer")
        m.detailButtons.Push("play")
    end if
    buttons.Push("My List")
    m.detailButtons.Push("mylist")
    m.dButtons.buttons = buttons
    m.top.findNode("detailsPage").visible = true
    m.dButtons.setFocus(true)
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

' TODO(video): HLS + PlayReady/Widevine DRM (docs/platform-parity.md §4).
sub play(t as Object)
    if t = invalid or t.trailer = invalid then return
    m.playReturnArea = m.area
    c = CreateObject("roSGNode", "ContentNode")
    c.url = mediaUrl(t.trailer)
    c.title = t.title
    c.streamFormat = "mp4"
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
