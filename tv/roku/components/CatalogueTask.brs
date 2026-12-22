' One API call in a Task: roUrlTransfer and the registry can't be used on the render thread.
' MainScene decides what to send (token, X-Profile-Id, body) and handles refresh.

sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    req = m.top.request
    if req.registry <> invalid
        m.top.response = useRegistry(req)
        return
    end if

    ut = CreateObject("roUrlTransfer")
    ut.SetUrl(ApiBase() + req.path)
    ut.SetCertificatesFile("common:/certs/ca-bundle.crt")
    ut.InitClientCertificates()
    ut.AddHeader("Accept", "application/json")
    if req.token <> invalid and req.token <> "" then ut.AddHeader("Authorization", "Bearer " + req.token)
    if req.profileId <> invalid and req.profileId <> "" then ut.AddHeader("X-Profile-Id", req.profileId)
    ut.RetainBodyOnError(true)
    port = CreateObject("roMessagePort")
    ut.SetMessagePort(port)

    res = { kind: req.kind, ok: false, status: 0, request: req }
    method = "GET"
    if req.method <> invalid then method = req.method
    started = false
    if method = "POST" or method = "PUT"
        body = ""
        if req.body <> invalid then body = req.body
        if body <> "" then ut.AddHeader("Content-Type", "application/json")
        ut.SetRequest(method)
        started = ut.AsyncPostFromString(body)
    else
        if method <> "GET" then ut.SetRequest(method)
        started = ut.AsyncGetToString()
    end if

    if started
        msg = wait(15000, port)
        if type(msg) = "roUrlEvent"
            res.status = msg.GetResponseCode()
            json = invalid
            text = msg.GetString()
            if text <> invalid and text <> "" then json = ParseJson(text)
            if json <> invalid and json.success = true
                res.ok = true
                res.data = json.data
            else if json <> invalid and json.error <> invalid
                res.error = json.error
            else if res.status >= 200 and res.status < 300
                res.ok = true
            else if res.status <= 0
                res.status = 0
                res.error = { code: "NETWORK_ERROR", message: "Could not reach IMAXX TV." }
            else
                res.error = { code: "INTERNAL_ERROR", message: "Something went wrong." }
            end if
        else
            ut.AsyncCancel()
            res.error = { code: "NETWORK_ERROR", message: "The server took too long to respond." }
        end if
    else
        res.error = { code: "NETWORK_ERROR", message: "Could not reach IMAXX TV." }
    end if
    m.top.response = res
end sub

' The sign-in (a JSON string) survives restarts in the channel's registry.
function useRegistry(req as Object) as Object
    section = CreateObject("roRegistrySection", "session")
    res = { kind: req.kind, ok: true, status: 200, request: req, data: "" }
    if req.registry = "load"
        if section.Exists("value") then res.data = section.Read("value")
        if section.Exists("autoplay") then res.autoplay = section.Read("autoplay")
    else if req.registry = "autoplay"
        section.Write("autoplay", req.value)
        section.Flush()
    else
        if req.value = ""
            section.Delete("value")
        else
            section.Write("value", req.value)
        end if
        section.Flush()
    end if
    return res
end function
