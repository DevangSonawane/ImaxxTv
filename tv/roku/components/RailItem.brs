sub init()
    m.bg = m.top.findNode("bg")
    m.art = m.top.findNode("art")
    m.shade = m.top.findNode("shade")
    m.label = m.top.findNode("label")
    m.track = m.top.findNode("progressTrack")
    m.fill = m.top.findNode("progressFill")
end sub

sub onContent()
    c = m.top.itemContent
    if c = invalid then return
    m.art.uri = c.HDPosterUrl
    showTitle = c.showTitle = true
    m.label.text = c.title
    m.label.visible = showTitle
    m.shade.visible = showTitle
    hasProgress = c.progress <> invalid and c.progress > 0
    m.track.visible = hasProgress
    m.fill.visible = hasProgress
    onSize()
end sub

sub onSize()
    w = m.top.width
    h = m.top.height
    if w = 0 or h = 0 then return
    m.bg.width = w : m.bg.height = h
    m.art.width = w : m.art.height = h
    m.shade.width = w : m.shade.height = 70
    m.shade.translation = [0, h - 70]
    m.label.width = w - 28
    m.label.translation = [14, h - 62]
    m.track.width = w
    m.track.translation = [0, h - 6]
    c = m.top.itemContent
    if c <> invalid and c.progress <> invalid then m.fill.width = w * c.progress
    m.fill.translation = [0, h - 6]
end sub
