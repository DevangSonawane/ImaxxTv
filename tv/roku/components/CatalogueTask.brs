' Catalogue API GET in a Task (roUrlTransfer can't run on the render thread).
' Logged-out calls only: the Roku app has no TV sign-in yet, so no token / X-Profile-Id.

sub init()
    m.top.functionName = "run"
end sub

sub run()
    req = m.top.request
    ut = CreateObject("roUrlTransfer")
    ut.SetUrl(ApiBase() + req.path)
    ut.SetCertificatesFile("common:/certs/ca-bundle.crt")
    ut.InitClientCertificates()
    ut.AddHeader("Accept", "application/json")
    ut.RetainBodyOnError(true)
    port = CreateObject("roMessagePort")
    ut.SetMessagePort(port)
    res = { kind: req.kind, ok: false, request: req }
    if ut.AsyncGetToString()
        msg = wait(15000, port)
        if type(msg) = "roUrlEvent"
            json = ParseJson(msg.GetString())
            if json <> invalid and json.success = true
                res.ok = true
                res.data = json.data
            else if json <> invalid and json.error <> invalid
                res.error = json.error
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
