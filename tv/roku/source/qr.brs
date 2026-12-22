' QR codes for "Scan to sign in / pay". A port of tv/web/js/qr.js: byte mode, error
' correction L, versions 1-6 (up to 134 ASCII characters, enough for an activate or pay URL).
' QrMatrix(text) returns rows of 0/1, or invalid when the text is empty or too long.

function QrXor(a as Integer, b as Integer) as Integer
    return (a or b) - (a and b)
end function

function QrMul(a as Integer, b as Integer) as Integer
    r = 0
    while b > 0
        if (b and 1) = 1 then r = QrXor(r, a)
        a = a * 2
        if a >= 256 then a = QrXor(a, 285)
        b = Int(b / 2)
    end while
    return r
end function

' Reed-Solomon remainder of [data], [n] codewords.
function QrEcc(data as Object, n as Integer) as Object
    gen = [1]
    root = 1
    for i = 1 to n
        grown = []
        for j = 0 to gen.Count()
            v = 0
            if j < gen.Count() then v = gen[j]
            if j > 0 then v = QrXor(v, QrMul(gen[j - 1], root))
            grown.Push(v)
        end for
        gen = grown
        root = QrMul(root, 2)
    end for
    left = []
    for i = 1 to n
        left.Push(0)
    end for
    for each d in data
        f = QrXor(d, left[0])
        shifted = []
        for j = 0 to n - 1
            v = 0
            if j < n - 1 then v = left[j + 1]
            shifted.Push(QrXor(v, QrMul(gen[j + 1], f)))
        end for
        left = shifted
    end for
    return left
end function

' [size] = [data codewords, error-correction codewords per block, blocks]
function QrCodewords(bytes as Object, size as Object) as Object
    n = bytes.Count()
    data = [64 + Int(n / 16)]
    carry = n mod 16
    for each x in bytes
        data.Push(carry * 16 + Int(x / 16))
        carry = x mod 16
    end for
    data.Push(carry * 16)
    pad = 236
    while data.Count() < size[0]
        data.Push(pad)
        if pad = 236 then pad = 17 else pad = 236
    end while
    per = Int(size[0] / size[2])
    blocks = []
    checks = []
    for b = 0 to size[2] - 1
        block = []
        for i = 0 to per - 1
            block.Push(data[b * per + i])
        end for
        blocks.Push(block)
        checks.Push(QrEcc(block, size[1]))
    end for
    out = []
    for i = 0 to per - 1
        for each block in blocks
            out.Push(block[i])
        end for
    end for
    for i = 0 to size[1] - 1
        for each check in checks
            out.Push(check[i])
        end for
    end for
    return out
end function

' [q] = { n, m: modules, fixed: not data }
sub QrSet(q as Object, x as Integer, y as Integer, on as Boolean)
    if x < 0 or y < 0 or x >= q.n or y >= q.n then return
    v = 0
    if on then v = 1
    q.m[y][x] = v
    q.fixed[y][x] = true
end sub

' Square rings around a centre: light at the distances [a] and [b].
sub QrRings(q as Object, cx as Integer, cy as Integer, r as Integer, a as Integer, b as Integer)
    for dy = -r to r
        for dx = -r to r
            d = Abs(dx)
            if Abs(dy) > d then d = Abs(dy)
            QrSet(q, cx + dx, cy + dy, d <> a and d <> b)
        end for
    end for
end sub

function QrMatrix(text as Dynamic) as Dynamic
    if text = invalid or text = "" then return invalid
    bytes = []
    for i = 1 to Len(text)
        c = Asc(Mid(text, i, 1))
        if c > 127 then return invalid     ' URLs are ASCII
        bytes.Push(c)
    end for
    sizes = [[19, 7, 1], [34, 10, 1], [55, 15, 1], [80, 20, 1], [108, 26, 1], [136, 18, 2]]
    v = 0
    while v < sizes.Count() and bytes.Count() + 2 > sizes[v][0]
        v = v + 1
        if v = sizes.Count() then return invalid
    end while
    n = 21 + 4 * v
    q = { n: n, m: [], fixed: [] }
    for y = 0 to n - 1
        zeros = []
        free = []
        for x = 0 to n - 1
            zeros.Push(0)
            free.Push(false)
        end for
        q.m.Push(zeros)
        q.fixed.Push(free)
    end for

    for i = 0 to n - 1
        QrSet(q, 6, i, i mod 2 = 0)
        QrSet(q, i, 6, i mod 2 = 0)
    end for
    QrRings(q, 3, 3, 4, 2, 4)
    QrRings(q, n - 4, 3, 4, 2, 4)
    QrRings(q, 3, n - 4, 4, 2, 4)
    if v > 0 then QrRings(q, n - 7, n - 7, 2, 1, 1)

    ' Format bits for level L, mask 0 (0x77C4), lowest bit first.
    format = [0, 0, 1, 0, 0, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1]
    for i = 0 to 14
        bit = (format[i] = 1)
        if i < 6
            QrSet(q, 8, i, bit)
        else if i < 8
            QrSet(q, 8, i + 1, bit)
        else if i = 8
            QrSet(q, 7, 8, bit)
        else
            QrSet(q, 14 - i, 8, bit)
        end if
        if i < 8 then QrSet(q, n - 1 - i, 8, bit) else QrSet(q, 8, n - 15 + i, bit)
    end for
    QrSet(q, 8, n - 8, true)

    bits = []
    for each w in QrCodewords(bytes, sizes[v])
        p = 128
        while p > 0
            if w >= p
                bits.Push(1)
                w = w - p
            else
                bits.Push(0)
            end if
            p = Int(p / 2)
        end while
    end for
    k = 0
    up = true
    right = n - 1
    while right > 0
        if right = 6 then right = 5
        for i = 0 to n - 1
            y = i
            if up then y = n - 1 - i
            for c = 0 to 1
                x = right - c
                if not q.fixed[y][x]
                    on = 0
                    if k < bits.Count() then on = bits[k]
                    k = k + 1
                    if (x + y) mod 2 = 0 then on = 1 - on
                    q.m[y][x] = on
                end if
            end for
        end for
        up = not up
        right = right - 2
    end while
    return q.m
end function
