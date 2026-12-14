-- File: Modules/VersionCheck.lua
-- Description: Standalone RSA-1024 (RSASSA-PKCS1-v1_5 + SHA-256) signed P2P version
-- verification, anti-spoof / anti-spam / anti-CPU-DoS guard, update prompt, and /wim ver.
-- Matches AttuneParser (AP_VER) & TalorianTP (TTP_VER) cryptographic protocol (WOWPRIME-VER-V1).

local WIM = WIM;
local _G = _G;
local type = type;
local tostring = tostring;
local tonumber = tonumber;
local pcall = pcall;
local pairs = pairs;
local string = string;
local table = table;
local math = math;
local floor = math.floor;
local CreateFrame = CreateFrame;
local compat = WIM.utils.compat;

-- Master RSA-1024 public modulus (e = 65537), shared with AttuneParser & TalorianTP.
WIM.VERSION_PUBKEY_HEX = "ae8f5f6c37c6dd83d93fdbc4e2bfa05c06a254f9e9372bf891620cff777c4e0f7dd1973137caab2364be371ab7cfb6cdfc85f2b919a22c0f9fdf1ca1ce9b060d3682f620fb6aa905ec156f668964d6f4dc45ed74dddced71a6e2785990b0f7b1f7e9a81fded6b9c07deba42acb24e6db7aa8514a0168363dc7ef77150750b5a1";

---------------------------------------------------------------------------
-- 1. Pure Lua 5.1 SHA-256 + RSA-1024 Montgomery Verifier
---------------------------------------------------------------------------
do
    local MOD32 = 4294967296;
    -- Pure Lua 5.1 IEEE-754 bitwise ops via 16x16 nibble lookup tables.
    -- Deliberately ignores WoW 3.3.5a global `bit.*`, whose C signed-int32 cast
    -- overflows/clamps unsigned values >= 2^31 (0x80000000) used by SHA-256.
    local XOR4, AND4, POW2 = {}, {}, {};
    for i = 0, 32 do POW2[i] = 2 ^ i; end
    for a = 0, 15 do
        for b = 0, 15 do
            local x, an, p, va, vb = 0, 0, 1, a, b;
            for _ = 1, 4 do
                local da, db = va % 2, vb % 2;
                if (da ~= db) then x = x + p; end
                if (da == 1 and db == 1) then an = an + p; end
                va = (va - da) * 0.5;
                vb = (vb - db) * 0.5;
                p = p * 2;
            end
            XOR4[a * 16 + b] = x;
            AND4[a * 16 + b] = an;
        end
    end

    local function b_bxor(a, b)
        a = a % MOD32;
        b = b % MOD32;
        local res, mult = 0, 1;
        for _ = 1, 8 do
            local la = a % 16;
            local lb = b % 16;
            res = res + XOR4[la * 16 + lb] * mult;
            a = (a - la) * 0.0625;
            b = (b - lb) * 0.0625;
            mult = mult * 16;
        end
        return res;
    end

    local function b_band(a, b)
        a = a % MOD32;
        b = b % MOD32;
        local res, mult = 0, 1;
        for _ = 1, 8 do
            local la = a % 16;
            local lb = b % 16;
            res = res + AND4[la * 16 + lb] * mult;
            a = (a - la) * 0.0625;
            b = (b - lb) * 0.0625;
            mult = mult * 16;
        end
        return res;
    end

    local function b_bnot(a)
        return 4294967295 - (a % MOD32);
    end

    local function b_rshift(a, n)
        return floor((a % MOD32) / POW2[n]);
    end

    local function rrot32(x, n)
        x = x % MOD32;
        local d = POW2[n];
        local hi = floor(x / d);
        local lo = x - hi * d;
        return hi + lo * POW2[32 - n];
    end

    local K256 = {
        1116352408, 1899447441, 3049323471, 3921009573,  961987163, 1508970993, 2453635748, 2870763221,
        3624381080,  310598401,  607225278, 1426881987, 1925078388, 2162078206, 2614888103, 3248222580,
        3835390401, 4022224774,  264347078,  604807628,  770255983, 1249150122, 1555081692, 1996064986,
        2554220882, 2821834349, 2952996808, 3210313671, 3336571891, 3584528711,  113926993,  338241895,
         666307205,  773529912, 1294757372, 1396182291, 1695183700, 1986661051, 2177026350, 2456956037,
        2730485921, 2820302411, 3259730800, 3345764771, 3516065817, 3600352804, 4094571909,  275423344,
         430227734,  506948616,  659060556,  883997877,  958139571, 1322822218, 1537002063, 1747873779,
        1955562222, 2024104815, 2227730452, 2361852424, 2428436474, 2756734187, 3204031479, 3329325298,
    };

    local function Sha256Bytes(msg)
        local len = #msg;
        local bitlen = len * 8;
        local pad = string.char(128) .. string.rep("\0", (55 - len) % 64);
        local hi = floor(bitlen / MOD32);
        local lo = bitlen % MOD32;
        local m = msg .. pad .. string.char(
            floor(hi / 16777216) % 256, floor(hi / 65536) % 256, floor(hi / 256) % 256, hi % 256,
            floor(lo / 16777216) % 256, floor(lo / 65536) % 256, floor(lo / 256) % 256, lo % 256
        );
        local h0, h1, h2, h3 = 1779033703, 3144134277, 1013904242, 2773480762;
        local h4, h5, h6, h7 = 1359893119, 2600822924,  528734635, 1541459225;
        local w = {};
        for i = 1, #m, 64 do
            for j = 0, 15 do
                local b1, b2, b3, b4 = string.byte(m, i + j * 4, i + j * 4 + 3);
                w[j + 1] = ((b1 * 256 + b2) * 256 + b3) * 256 + b4;
            end
            for j = 17, 64 do
                local w15, w2 = w[j - 15], w[j - 2];
                local s0 = b_bxor(b_bxor(rrot32(w15, 7), rrot32(w15, 18)), b_rshift(w15, 3));
                local s1 = b_bxor(b_bxor(rrot32(w2, 17), rrot32(w2, 19)), b_rshift(w2, 10));
                w[j] = (w[j - 16] + s0 + w[j - 7] + s1) % MOD32;
            end
            local a, b, c, d, e, f, g, h = h0, h1, h2, h3, h4, h5, h6, h7;
            for j = 1, 64 do
                local S1 = b_bxor(b_bxor(rrot32(e, 6), rrot32(e, 11)), rrot32(e, 25));
                local ch = b_bxor(b_band(e, f), b_band(b_bnot(e), g));
                local t1 = (h + S1 + ch + K256[j] + w[j]) % MOD32;
                local S0 = b_bxor(b_bxor(rrot32(a, 2), rrot32(a, 13)), rrot32(a, 22));
                local maj = b_bxor(b_bxor(b_band(a, b), b_band(a, c)), b_band(b, c));
                local t2 = (S0 + maj) % MOD32;
                h = g; g = f; f = e; e = (d + t1) % MOD32;
                d = c; c = b; b = a; a = (t1 + t2) % MOD32;
            end
            h0 = (h0 + a) % MOD32; h1 = (h1 + b) % MOD32; h2 = (h2 + c) % MOD32; h3 = (h3 + d) % MOD32;
            h4 = (h4 + e) % MOD32; h5 = (h5 + f) % MOD32; h6 = (h6 + g) % MOD32; h7 = (h7 + h) % MOD32;
        end
        local hs = { h0, h1, h2, h3, h4, h5, h6, h7 };
        local out = {};
        for i = 1, 8 do
            local v = hs[i];
            out[#out + 1] = string.char(floor(v / 16777216) % 256, floor(v / 65536) % 256, floor(v / 256) % 256, v % 256);
        end
        return table.concat(out);
    end

    local B64_MAP = {};
    local B64_ALPHA = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    for i = 1, 64 do
        B64_MAP[string.byte(B64_ALPHA, i)] = i - 1;
    end

    local function B64UrlDecode128(s)
        if (type(s) ~= "string" or #s ~= 171) then return nil; end
        local out = {};
        local acc, bits = 0, 0;
        for i = 1, 171 do
            local v = B64_MAP[string.byte(s, i)];
            if (not v) then return nil; end
            acc = acc * 64 + v;
            bits = bits + 6;
            if (bits >= 8) then
                bits = bits - 8;
                local div = 2 ^ bits;
                local byteVal = floor(acc / div);
                acc = acc - byteVal * div;
                out[#out + 1] = string.char(byteVal);
            end
        end
        -- Reject non-canonical trailing padding bits to prevent cache-bypass malleability
        if (#out ~= 128 or acc ~= 0) then return nil; end
        return table.concat(out);
    end

    local function HexToBytes(hx)
        if (type(hx) ~= "string" or (#hx % 2) ~= 0) then return nil; end
        local out = {};
        for i = 1, #hx, 2 do
            local b = tonumber(hx:sub(i, i + 1), 16);
            if (not b) then return nil; end
            out[#out + 1] = string.char(b);
        end
        return table.concat(out);
    end

    local BASE = 65536;
    local NLIMBS = 64;
    local EM_PREFIX = "\0\1" .. string.rep("\255", 74) .. "\0" .. HexToBytes("3031300d060960864801650304020105000420");

    local function BytesToLimbs(bs)
        local t = {};
        for i = 1, NLIMBS do
            local idx = (NLIMBS - i) * 2 + 1;
            local b1, b2 = string.byte(bs, idx, idx + 1);
            t[i] = b1 * 256 + b2;
        end
        return t;
    end

    local function LimbsToBytes(t)
        local out = {};
        for i = NLIMBS, 1, -1 do
            local v = t[i] or 0;
            out[#out + 1] = string.char(floor(v / 256), v % 256);
        end
        return table.concat(out);
    end

    local function CmpLimbs(a, b)
        for i = NLIMBS, 1, -1 do
            if (a[i] ~= b[i]) then return (a[i] > b[i]) and 1 or -1; end
        end
        return 0;
    end

    local verifierPool = {};

    function WIM.BuildVersionVerifier(pubHex)
        if (type(pubHex) ~= "string" or #pubHex ~= 256) then return nil; end
        if (verifierPool[pubHex]) then return verifierPool[pubHex]; end

        local N, N_PRIME, R2, ONE;
        local cache = {};
        local cacheOrder = {};

        local function InitModulus()
            if (N) then return true; end
            local nBytes = HexToBytes(pubHex);
            if (not nBytes or #nBytes ~= 128) then return false; end
            N = BytesToLimbs(nBytes);
            if ((N[1] % 2) == 0) then N = nil; return false; end
            local n0 = N[1];
            local inv = 1;
            for _ = 1, 4 do
                inv = (inv * (2 - n0 * inv)) % BASE;
            end
            N_PRIME = (BASE - inv) % BASE;
            R2 = {};
            ONE = {};
            for i = 1, NLIMBS do
                R2[i] = 0;
                ONE[i] = 0;
            end
            R2[1] = 1;
            ONE[1] = 1;
            for _ = 1, 2048 do
                local carry = 0;
                for i = 1, NLIMBS do
                    local v = R2[i] * 2 + carry;
                    if (v >= BASE) then v = v - BASE; carry = 1; else carry = 0; end
                    R2[i] = v;
                end
                if (carry > 0 or CmpLimbs(R2, N) >= 0) then
                    local borrow = 0;
                    for i = 1, NLIMBS do
                        local d = R2[i] - N[i] - borrow;
                        if (d < 0) then d = d + BASE; borrow = 1; else borrow = 0; end
                        R2[i] = d;
                    end
                end
            end
            return true;
        end

        local function MontMul(a, b)
            local t = {};
            for i = 1, NLIMBS + 2 do t[i] = 0; end
            for i = 1, NLIMBS do
                local ai = a[i];
                local carry = 0;
                for j = 1, NLIMBS do
                    local s = t[j] + ai * b[j] + carry;
                    local lo = s % BASE;
                    t[j] = lo;
                    carry = (s - lo) / BASE;
                end
                local s1 = t[NLIMBS + 1] + carry;
                local lo1 = s1 % BASE;
                t[NLIMBS + 1] = lo1;
                t[NLIMBS + 2] = t[NLIMBS + 2] + (s1 - lo1) / BASE;

                local m = (t[1] * N_PRIME) % BASE;
                local s0 = t[1] + m * N[1];
                carry = s0 / BASE;
                for j = 2, NLIMBS do
                    local s = t[j] + m * N[j] + carry;
                    local lo = s % BASE;
                    t[j - 1] = lo;
                    carry = (s - lo) / BASE;
                end
                local sn = t[NLIMBS + 1] + carry;
                local lon = sn % BASE;
                t[NLIMBS] = lon;
                t[NLIMBS + 1] = t[NLIMBS + 2] + (sn - lon) / BASE;
                t[NLIMBS + 2] = 0;
            end
            local ge = (t[NLIMBS + 1] > 0);
            if (not ge) then ge = (CmpLimbs(t, N) >= 0); end
            if (ge) then
                local borrow = 0;
                for i = 1, NLIMBS do
                    local d = t[i] - N[i] - borrow;
                    if (d < 0) then d = d + BASE; borrow = 1; else borrow = 0; end
                    t[i] = d;
                end
            end
            t[NLIMBS + 1] = nil;
            t[NLIMBS + 2] = nil;
            return t;
        end

        local function Verify(prefix, ver, sigB64, cacheOnly)
            if (type(prefix) ~= "string" or type(ver) ~= "string" or type(sigB64) ~= "string") then
                return false, false;
            end
            if (#sigB64 ~= 171) then return false, false; end
            local ck = prefix .. "|" .. ver .. "|" .. sigB64;
            local cached = cache[ck];
            if (cached ~= nil) then
                return cached, true;
            end
            if (cacheOnly) then
                return nil, false;
            end
            local sigBytes = B64UrlDecode128(sigB64);
            if (not sigBytes) then return false, false; end
            if (not InitModulus()) then return false, false; end
            local s = BytesToLimbs(sigBytes);
            local ok = false;
            if (CmpLimbs(s, N) < 0) then
                local sR = MontMul(s, R2);
                local x = sR;
                for _ = 1, 16 do
                    x = MontMul(x, x);
                end
                x = MontMul(x, sR);
                local res = MontMul(x, ONE);
                local expected = EM_PREFIX .. Sha256Bytes("WOWPRIME-VER-V1|" .. prefix .. "|" .. ver);
                ok = (LimbsToBytes(res) == expected);
            end
            if (#cacheOrder >= 32) then
                local old = table.remove(cacheOrder, 1);
                if (old) then cache[old] = nil; end
            end
            cache[ck] = ok;
            cacheOrder[#cacheOrder + 1] = ck;
            return ok, false;
        end

        verifierPool[pubHex] = Verify;
        return Verify;
    end

    function WIM.VerifyVersionSignature(prefix, ver, sigB64, overridePubHex)
        local fn = WIM.BuildVersionVerifier(overridePubHex or WIM.VERSION_PUBKEY_HEX);
        if (not fn) then return false; end
        local ok = fn(prefix, ver, sigB64);
        return ok == true;
    end
end

---------------------------------------------------------------------------
-- 2. Strict SemVer Parsing (3.20.2-335a) & Plausible Upgrade Bounds
---------------------------------------------------------------------------
local function ParseWimVersion(v, strictWire)
    if (type(v) ~= "string") then return nil; end
    local sMaj, sMin, sPat;
    if (strictWire) then
        if (#v < 10 or #v > 18) then return nil; end
        sMaj, sMin, sPat = v:match("^(%d+)%.(%d+)%.(%d+)%-335a$");
        if (not sMaj or not sMin or not sPat) then return nil; end
        if ((#sMaj > 1 and sMaj:sub(1, 1) == "0")
            or (#sMin > 1 and sMin:sub(1, 1) == "0")
            or (#sPat > 1 and sPat:sub(1, 1) == "0")) then
            return nil;
        end
    else
        local clean = v:match("^%s*[vV]?(.-)%s*$") or v;
        clean = clean:gsub("%-335a$", "");
        sMaj, sMin, sPat = clean:match("^(%d+)%.(%d+)%.?(%d*)$");
        if (not sMaj or not sMin) then return nil; end
        if (sPat == "") then sPat = "0"; end
    end
    local maj = tonumber(sMaj);
    local min = tonumber(sMin);
    local pat = tonumber(sPat);
    if (not maj or not min or not pat) then return nil; end
    if (maj > 20 or min > 99 or pat > 99) then return nil; end
    return maj, min, pat;
end

function WIM.CompareVersions(_, a, b)
    if (type(_) == "string" and b == nil) then
        -- Support both WIM:CompareVersions(a, b) and WIM.CompareVersions(a, b)
        b = a;
        a = _;
    end
    local a1, a2, a3 = ParseWimVersion(a, false);
    local b1, b2, b3 = ParseWimVersion(b, false);
    if (not a1 or not b1) then return 0; end
    if (a1 ~= b1) then return (a1 > b1) and 1 or -1; end
    if (a2 ~= b2) then return (a2 > b2) and 1 or -1; end
    if (a3 ~= b3) then return (a3 > b3) and 1 or -1; end
    return 0;
end

function WIM.IsPlausibleUpgrade(newVer, curVer)
    local a1, a2, a3 = ParseWimVersion(newVer, true);
    local b1, b2, b3 = ParseWimVersion(curVer, false);
    if (not a1 or not b1) then return false; end
    if (a1 < b1 or (a1 == b1 and a2 < b2) or (a1 == b1 and a2 == b2 and a3 <= b3)) then
        return false;
    end
    local dMaj = a1 - b1;
    if (dMaj > 1) then return false; end
    if (dMaj == 0) then
        if ((a2 - b2) > 8) then return false; end
        if (a2 == b2 and (a3 - b3) > 25) then return false; end
    else
        if (a2 > 5 or a3 > 25) then return false; end
    end
    return true;
end

---------------------------------------------------------------------------
-- 3. P2P Version Checker, Anti-Spoof / Anti-Spam Guard, UI & /wim ver
---------------------------------------------------------------------------
do
    local VER_PREFIX = "WIM_VER";
    local ADDON_NAME = "WIM";
    local ADDON_TITLE = "WIM";
    local CHANNEL_COOLDOWN = 60;
    local REPLY_COOLDOWN = 20;
    local SENDER_WINDOW = 30;
    local SENDER_MAX_MSGS = 4;
    local MAX_TRACKED_SENDERS = 128;
    local RSA_WINDOW = 10;
    local RSA_MAX_FRESH = 4;
    local ALLOWED_DISTS = {
        GUILD = true,
        RAID = true,
        PARTY = true,
        BATTLEGROUND = true,
    };

    local remoteBestVer = nil;
    local remoteBestSig = nil;
    local remoteBestSender = nil;
    local promptedDay = nil;
    local pendingPrompt = false;
    local lastSentAt = {};
    local lastReplyAt = {};
    local blockedSenders = {};
    local blockedCount = 0;
    local senderState = {};
    local senderCount = 0;
    local rsaWinStart = 0;
    local rsaWinCount = 0;
    local rejectedCount = 0;
    local verifiedCount = 0;
    local lastRejectReason = nil;
    local localAuthKey = nil;
    local localAuthResult = false;
    local localAuthReason = "ok";
    local promptFrame, linkFrame;
    local fallbackDB = {};

    local function GetNow()
        return (type(_G.GetTime) == "function" and _G.GetTime()) or 0;
    end

    local function GetCurVer()
        return tostring(WIM.VERSION or WIM.version or "0.0.0-335a");
    end

    local function GetCurSig()
        return type(WIM.VERSION_SIG) == "string" and WIM.VERSION_SIG or nil;
    end

    local function GetVerifier()
        return WIM.BuildVersionVerifier(WIM.VERSION_PUBKEY_HEX);
    end

    local function EnsureUpdateDB()
        if (type(WIM.db) == "table") then
            WIM.db.versionCheck = WIM.db.versionCheck or {};
            return WIM.db.versionCheck;
        end
        return fallbackDB;
    end

    local function IsCombatLocked()
        return type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() and true or false;
    end

    local function GetTodayKey()
        if (type(WIM._GetTodayKey) == "function") then
            return tostring(WIM._GetTodayKey());
        end
        if (type(_G.date) == "function") then
            return _G.date("%Y-%m-%d");
        end
        return "session";
    end
    WIM.GetUpdateTodayKey = function() return GetTodayKey(); end;

    local function Reject(reason)
        rejectedCount = rejectedCount + 1;
        lastRejectReason = reason;
    end

    local function MuteSender(sender, reason)
        if (sender and not blockedSenders[sender]) then
            if (blockedCount >= MAX_TRACKED_SENDERS) then
                blockedSenders = {};
                blockedCount = 0;
            end
            blockedSenders[sender] = reason or true;
            blockedCount = blockedCount + 1;
        end
        Reject(reason);
    end

    local function VerifySigned(ver, sig, cacheOnly)
        local fn = GetVerifier();
        if (not fn) then return false, false; end
        return fn(VER_PREFIX, ver, sig, cacheOnly);
    end

    local function VerifySignedWithBudget(ver, sig, now)
        local sigOk, fromCache = VerifySigned(ver, sig, true);
        if (fromCache) then
            return sigOk, false;
        end
        if ((now - rsaWinStart) >= RSA_WINDOW) then
            rsaWinStart = now;
            rsaWinCount = 0;
        end
        if (rsaWinCount >= RSA_MAX_FRESH) then
            return false, true;
        end
        rsaWinCount = rsaWinCount + 1;
        local fullOk = VerifySigned(ver, sig, false);
        return (fullOk == true), false;
    end

    function WIM:IsLocalBuildAuthentic()
        local cur = GetCurVer();
        local sig = GetCurSig() or "";
        local tocVer = "";
        if (type(_G.GetAddOnMetadata) == "function") then
            local okM, mv = pcall(_G.GetAddOnMetadata, ADDON_NAME, "Version");
            if (okM and type(mv) == "string" and mv ~= "") then
                tocVer = mv:match("^%s*(.-)%s*$") or mv;
            end
        end
        local key = cur .. "|" .. tocVer .. "|" .. sig .. "|" .. tostring(WIM.VERSION_PUBKEY_HEX);
        if (localAuthKey == key) then
            return localAuthResult;
        end
        local auth = false;
        local reason = "ok";
        if (ParseWimVersion(cur, true) == nil) then
            reason = "bad_ver";
        elseif (tocVer ~= "" and tocVer ~= cur) then
            reason = "toc_mismatch";
        elseif (#sig ~= 171) then
            reason = "bad_sig_len";
        else
            local ok = VerifySigned(cur, sig, false);
            if (ok == true) then
                auth = true;
            else
                reason = "rsa_mismatch";
            end
        end
        localAuthKey = key;
        localAuthResult = auth;
        localAuthReason = reason;
        return auth;
    end

    function WIM:GetVersionSecurityStats()
        local isAuth = WIM:IsLocalBuildAuthentic();
        return {
            authentic = isAuth,
            authReason = localAuthReason,
            blockedCount = blockedCount,
            rejectedCount = rejectedCount,
            verifiedCount = verifiedCount,
            lastRejectReason = lastRejectReason,
        };
    end

    function WIM:GetAvailableUpdateVersion()
        if (remoteBestVer and WIM.IsPlausibleUpgrade(remoteBestVer, GetCurVer())) then
            return remoteBestVer;
        end
        return nil;
    end

    function WIM:IsUpdateDismissedToday()
        local udb = EnsureUpdateDB();
        return udb.updateDismissDay == GetTodayKey();
    end

    function WIM:IsUpdateIgnored(ver)
        local v = ver or WIM:GetAvailableUpdateVersion();
        if (not v) then return false; end
        local udb = EnsureUpdateDB();
        return udb.ignoredRemoteVer == v;
    end

    local function makeDialogFrame(name, w, h, yOff, titleText)
        local f = CreateFrame("Frame", name, _G.UIParent);
        f:SetSize(w, h);
        f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, yOff or 70);
        f:SetFrameStrata("DIALOG");
        f:SetToplevel(true);
        f:EnableMouse(true);
        f:SetMovable(true);
        f:RegisterForDrag("LeftButton");
        f:SetScript("OnDragStart", f.StartMoving);
        f:SetScript("OnDragStop", f.StopMovingOrSizing);
        if (f.SetBackdrop) then
            f:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8X8",
                edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                tile = false,
                edgeSize = 14,
                insets = { left = 3, right = 3, top = 3, bottom = 3 },
            });
            f:SetBackdropColor(0.06, 0.06, 0.08, 0.96);
            f:SetBackdropBorderColor(0.78, 0.62, 0.25, 0.95);
        end
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge");
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14);
        title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -14);
        title:SetJustifyH("LEFT");
        title:SetText(titleText);
        f.title = title;

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton");
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2);
        closeBtn:SetScript("OnClick", function() f:Hide(); end);
        f.closeBtn = closeBtn;

        if (type(_G.UISpecialFrames) == "table") then
            table.insert(_G.UISpecialFrames, name);
        end
        f:Hide();
        return f;
    end

    local function makeDialogBtn(parent, w, h, label)
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate");
        b:SetSize(w, h);
        b:SetText(label);
        return b;
    end

    function WIM:ShowUpdateLinkDialog(remoteVer)
        local curVer = GetCurVer();
        local rVer = remoteVer or WIM:GetAvailableUpdateVersion();
        local url = tostring(WIM.RELEASES_URL or WIM.GITHUB_URL or "https://github.com/Soodoqie/WIM-3.3.5a/releases/latest");
        local tg = tostring(WIM.TELEGRAM_URL or "https://t.me/sodooqie");

        if (not linkFrame) then
            local f = makeDialogFrame("WIMUpdateLinkFrame", 436, 178, 50, "|cffffd200Обновление " .. ADDON_TITLE .. "|r");

            local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
            sub:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -42);
            sub:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -42);
            sub:SetJustifyH("LEFT");
            f.sub = sub;

            local eb = CreateFrame("EditBox", "WIMUpdateLinkEditBox", f, "InputBoxTemplate");
            eb:SetSize(400, 24);
            eb:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -86);
            eb:SetAutoFocus(false);
            eb:SetScript("OnEscapePressed", function() f:Hide(); end);
            eb:SetScript("OnEnterPressed", function() f:Hide(); end);
            eb:SetScript("OnTextChanged", function(self)
                if (f._url and self:GetText() ~= f._url) then
                    self:SetText(f._url);
                    self:HighlightText();
                end
            end);
            f.editBox = eb;

            local tgText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall");
            tgText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 18);
            tgText:SetText("|cff94a3b8По багам (TG):|r |cff69ccf0" .. tg .. "|r");
            f.tgText = tgText;

            local closeBtn = makeDialogBtn(f, 96, 22, "Закрыть");
            closeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 14);
            closeBtn:SetScript("OnClick", function() f:Hide(); end);

            linkFrame = f;
        end

        if (rVer) then
            linkFrame.sub:SetText(string.format(
                "Доступна подтвержденная версия |cff4ade80v%s|r (у вас v%s). Нажмите |cffffd200Ctrl+C|r, чтобы скопировать ссылку на релиз:",
                tostring(rVer), curVer
            ));
        else
            linkFrame.sub:SetText(string.format(
                "Текущая версия |cffffffffv%s|r. Нажмите |cffffd200Ctrl+C|r, чтобы скопировать ссылку на релизы:",
                curVer
            ));
        end
        linkFrame._url = url;
        linkFrame.editBox:SetText(url);
        linkFrame:Show();
        linkFrame.editBox:SetFocus();
        linkFrame.editBox:HighlightText();
        return linkFrame;
    end

    function WIM:ShowUpdatePrompt(remoteVer, force)
        local curVer = GetCurVer();
        local rVer = remoteVer or WIM:GetAvailableUpdateVersion();
        if (not rVer or not WIM.IsPlausibleUpgrade(rVer, curVer)) then return nil; end
        local today = GetTodayKey();
        if (not force) then
            if (promptedDay == today or WIM:IsUpdateDismissedToday() or WIM:IsUpdateIgnored(rVer)) then
                return nil;
            end
            if (IsCombatLocked()) then
                pendingPrompt = true;
                return nil;
            end
        end
        promptedDay = today;
        pendingPrompt = false;

        if (not promptFrame) then
            local f = makeDialogFrame("WIMUpdatePromptFrame", 420, 206, 70, "|cffffd200Доступно обновление " .. ADDON_TITLE .. "|r");

            local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight");
            body:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -46);
            body:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -46);
            body:SetJustifyH("LEFT");
            f.body = body;

            local yesBtn = makeDialogBtn(f, 182, 24, "Да - открыть ссылку");
            yesBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 44);
            yesBtn:SetScript("OnClick", function()
                local v = f._remoteVer;
                f:Hide();
                WIM:ShowUpdateLinkDialog(v);
            end);
            f.yesBtn = yesBtn;

            local noBtn = makeDialogBtn(f, 182, 24, "Нет - не сегодня");
            noBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 44);
            noBtn:SetScript("OnClick", function()
                local udb = EnsureUpdateDB();
                udb.updateDismissDay = GetTodayKey();
                f:Hide();
            end);
            f.noBtn = noBtn;

            local skipBtn = makeDialogBtn(f, 232, 22, "Пропустить эту версию");
            skipBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 14);
            skipBtn:SetScript("OnClick", function()
                local udb = EnsureUpdateDB();
                if (f._remoteVer) then
                    udb.ignoredRemoteVer = f._remoteVer;
                end
                f:Hide();
            end);
            f.skipBtn = skipBtn;

            promptFrame = f;
        end

        promptFrame._remoteVer = rVer;
        promptFrame.body:SetText(string.format(
            "Обнаружена более новая версия аддона %s |cff4ade80[подпись OK]|r!\nТекущая: |cff94a3b8v%s|r   ->   Новая: |cff4ade80v%s|r\n\nОткрыть окно с копируемой ссылкой на последний релиз?",
            ADDON_TITLE, curVer, tostring(rVer)
        ));
        promptFrame.skipBtn:SetText("Пропустить v" .. tostring(rVer));
        promptFrame:Show();
        return promptFrame;
    end

    local function SendVerOnChannel(ch, isReply, force, legacyPlain)
        if (type(_G.SendAddonMessage) ~= "function") then return false; end
        if (not ALLOWED_DISTS[ch]) then return false; end
        -- Self-integrity guard: never broadcast from a locally modified/unsigned build
        if (not WIM:IsLocalBuildAuthentic()) then return false; end
        local now = GetNow();
        if (not force and not isReply and lastSentAt[ch] and (now - lastSentAt[ch]) < CHANNEL_COOLDOWN) then
            return false;
        end
        if (not isReply) then
            lastSentAt[ch] = now;
        end
        local cur = GetCurVer();
        local sig = GetCurSig();
        local payload;
        if (legacyPlain or not sig or #sig ~= 171) then
            payload = (isReply and "V:" or "Q:") .. cur;
        else
            payload = (isReply and "S:" or "R:") .. cur .. ":" .. sig;
        end
        return pcall(_G.SendAddonMessage, VER_PREFIX, payload, ch);
    end

    function WIM:CheckForUpdates(forceBroadcast)
        if (not WIM:IsLocalBuildAuthentic()) then return false; end
        local sentAny = false;
        if (type(_G.IsInGuild) == "function" and _G.IsInGuild()) then
            if (SendVerOnChannel("GUILD", false, forceBroadcast, false)) then sentAny = true; end
        end
        local inBG = (type(_G.UnitInBattleground) == "function" and _G.UnitInBattleground("player") ~= nil);
        local nRaid = (type(_G.GetNumRaidMembers) == "function" and _G.GetNumRaidMembers()) or 0;
        local nParty = (type(_G.GetNumPartyMembers) == "function" and _G.GetNumPartyMembers()) or 0;
        if (inBG) then
            if (SendVerOnChannel("BATTLEGROUND", false, forceBroadcast, false)) then sentAny = true; end
        elseif (nRaid > 0) then
            if (SendVerOnChannel("RAID", false, forceBroadcast, false)) then sentAny = true; end
        elseif (nParty > 0) then
            if (SendVerOnChannel("PARTY", false, forceBroadcast, false)) then sentAny = true; end
        end
        return sentAny;
    end

    local function OnVersionAddonMessage(prefix, msg, dist, sender)
        if (prefix ~= VER_PREFIX or type(msg) ~= "string") then return; end
        if (#msg < 12 or #msg > 240) then
            Reject("bad_len");
            return;
        end
        -- Layer 3: strict channel whitelist (blocks WHISPER / SAY / YELL / OFFICER spoofing)
        if (not ALLOWED_DISTS[dist]) then
            Reject("bad_channel");
            return;
        end
        if (type(sender) ~= "string" or sender == "") then
            Reject("no_sender");
            return;
        end
        local baseSender = sender:match("^([^%-]+)") or sender;
        if (baseSender == "") then
            Reject("no_sender");
            return;
        end
        local me = type(_G.UnitName) == "function" and _G.UnitName("player") or nil;
        if (me and baseSender == me) then return; end

        -- Layer 4a: O(1) drop for session-muted spoofers/spammers (zero crypto CPU)
        if (blockedSenders[baseSender]) then
            Reject("sender_muted");
            return;
        end

        local now = GetNow();
        local st = senderState[baseSender];
        if (not st) then
            if (senderCount >= MAX_TRACKED_SENDERS) then
                senderState = {};
                senderCount = 0;
            end
            st = { winStart = now, winCount = 0, strikes = 0, claimedVer = nil };
            senderState[baseSender] = st;
            senderCount = senderCount + 1;
        end
        if ((now - st.winStart) >= SENDER_WINDOW) then
            st.winStart = now;
            st.winCount = 0;
        end
        st.winCount = st.winCount + 1;
        if (st.winCount > SENDER_MAX_MSGS) then
            MuteSender(baseSender, "flood");
            return;
        end

        -- Parse signed (S/R) or legacy unsigned (V/Q) wire message
        local isSigned = false;
        local kind, ver, sig = msg:match("^([SR]):([%d%.]+%-335a):([A-Za-z0-9_%-]+)$");
        if (kind and ver and sig) then
            isSigned = true;
        else
            kind, ver = msg:match("^([VQ]):([%d%.]+%-335a)$");
            sig = nil;
        end
        if (not kind or not ver) then
            MuteSender(baseSender, "malformed");
            return;
        end

        -- Layer 2: strict semver syntax & absolute bounds
        if (ParseWimVersion(ver, true) == nil) then
            MuteSender(baseSender, "invalid_ver");
            return;
        end

        -- Layer 4b: version-hopping detection (same sender changing claimed version mid-session)
        if (st.claimedVer and st.claimedVer ~= ver) then
            MuteSender(baseSender, "version_hop");
            return;
        end
        st.claimedVer = ver;

        local curVer = GetCurVer();
        local cmp = WIM:CompareVersions(ver, curVer);
        if (cmp > 0) then
            -- Layer 2b: realistic jump bound before spending any RSA CPU
            if (not WIM.IsPlausibleUpgrade(ver, curVer)) then
                MuteSender(baseSender, "implausible_jump");
                return;
            end

            -- Layer 1: RSA-1024 + SHA-256 cryptographic authenticity check
            if (not isSigned) then
                st.strikes = st.strikes + 1;
                if (st.strikes >= 2) then
                    MuteSender(baseSender, "unsigned_spoof");
                else
                    Reject("unsigned");
                end
                return;
            end
            -- Layer 4c: check uncached RSA budget BEFORE executing big-int math (anti-CPU-DoS)
            local sigOk, rateLimited = VerifySignedWithBudget(ver, sig, now);
            if (rateLimited) then
                Reject("rsa_rate_limit");
                return;
            end
            if (not sigOk) then
                MuteSender(baseSender, "bad_signature");
                return;
            end
            verifiedCount = verifiedCount + 1;

            if (not remoteBestVer or WIM:CompareVersions(ver, remoteBestVer) > 0) then
                remoteBestVer = ver;
                remoteBestSig = sig;
                remoteBestSender = baseSender;
                local udb = EnsureUpdateDB();
                udb.lastSeenRemoteVer = ver;
                udb.lastSeenRemoteSig = sig;
            end
            if (promptedDay ~= GetTodayKey()
                and not WIM:IsUpdateDismissedToday()
                and not WIM:IsUpdateIgnored(remoteBestVer)) then
                if (IsCombatLocked()) then
                    pendingPrompt = true;
                else
                    WIM:ShowUpdatePrompt(remoteBestVer, false);
                end
            end
        elseif (kind == "S" and cmp == 0 and isSigned) then
            -- Peer already broadcast our same version on this channel -> suppress duplicate reply
            local sigOk, rateLimited = VerifySignedWithBudget(ver, sig, now);
            if (not rateLimited and sigOk) then
                lastReplyAt[dist] = now;
            end
        elseif ((kind == "R" or kind == "Q") and cmp < 0) then
            -- Anti-amplification reply cooldown + only reply from authentic local build
            if (not WIM:IsLocalBuildAuthentic()) then return; end
            if (not lastReplyAt[dist] or (now - lastReplyAt[dist]) >= REPLY_COOLDOWN) then
                lastReplyAt[dist] = now;
                SendVerOnChannel(dist, true, true, (kind == "Q"));
            end
        end
    end

    local verFrame = CreateFrame("Frame", "WIM_VersionCheckFrame");
    verFrame:RegisterEvent("PLAYER_LOGIN");
    verFrame:RegisterEvent("PLAYER_ENTERING_WORLD");
    verFrame:RegisterEvent("PARTY_MEMBERS_CHANGED");
    verFrame:RegisterEvent("RAID_ROSTER_UPDATE");
    verFrame:RegisterEvent("CHAT_MSG_ADDON");
    verFrame:RegisterEvent("PLAYER_REGEN_ENABLED");

    local enterScheduled = false;
    local groupScheduled = false;

    verFrame:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
        if (event == "PLAYER_LOGIN") then
            local udb = EnsureUpdateDB();
            local savedVer = udb.lastSeenRemoteVer;
            local savedSig = udb.lastSeenRemoteSig;
            local cur = GetCurVer();
            local validSaved = false;
            if (type(savedVer) == "string" and WIM.IsPlausibleUpgrade(savedVer, cur)) then
                if (type(savedSig) == "string" and #savedSig == 171) then
                    local ok = VerifySigned(savedVer, savedSig);
                    validSaved = (ok == true);
                end
            end
            if (validSaved) then
                remoteBestVer = savedVer;
                remoteBestSig = savedSig;
            else
                -- Auto-heal any stale, unverified or poisoned SavedVariables entry
                udb.lastSeenRemoteVer = nil;
                udb.lastSeenRemoteSig = nil;
            end
        elseif (event == "CHAT_MSG_ADDON") then
            OnVersionAddonMessage(a1, a2, a3, a4);
        elseif (event == "PLAYER_ENTERING_WORLD") then
            if (not enterScheduled) then
                enterScheduled = true;
                compat.After(4.0, function()
                    enterScheduled = false;
                    WIM:CheckForUpdates(false);
                end);
            end
        elseif (event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE") then
            if (not groupScheduled) then
                groupScheduled = true;
                compat.After(2.0, function()
                    groupScheduled = false;
                    WIM:CheckForUpdates(false);
                end);
            end
        elseif (event == "PLAYER_REGEN_ENABLED") then
            if (pendingPrompt and remoteBestVer
                and promptedDay ~= GetTodayKey()
                and not WIM:IsUpdateDismissedToday()
                and not WIM:IsUpdateIgnored(remoteBestVer)) then
                WIM:ShowUpdatePrompt(remoteBestVer, false);
            end
        end
    end);

    -- Slash commands: /wim ver | /wim version | /wim update
    local function printVersionStatus()
        WIM:CheckForUpdates(true);
        local rem = WIM:GetAvailableUpdateVersion();
        local st = WIM:GetVersionSecurityStats();
        local sigTag = "";
        if (st) then
            sigTag = st.authentic and " |cff4ade80[RSA OK]|r"
                or (" |cffff6b6b[подпись не валидна: " .. tostring(st.authReason or "err") .. " - рассылка отключена]|r");
            if ((st.blockedCount or 0) > 0) then
                sigTag = sigTag .. " |cff94a3b8(заблок. спам: " .. tostring(st.blockedCount) .. ")|r";
            end
        end
        if (_G.DEFAULT_CHAT_FRAME and _G.DEFAULT_CHAT_FRAME.AddMessage) then
            _G.DEFAULT_CHAT_FRAME:AddMessage(string.format(
                "|cff69ccf0[WIM]|r Версия: |cffffffffv%s|r%s%s | Последний релиз: |cff69ccf0%s|r | По багам (TG): |cff69ccf0%s|r",
                GetCurVer(),
                rem and (" (|cff40ff40доступна v" .. tostring(rem) .. "|r)") or " (актуально)",
                sigTag,
                tostring(WIM.RELEASES_URL or WIM.GITHUB_URL),
                tostring(WIM.TELEGRAM_URL)
            ));
        end
        if (rem) then
            WIM:ShowUpdatePrompt(rem, true);
        end
    end

    if (WIM.RegisterSlashCommand) then
        WIM.RegisterSlashCommand("ver", printVersionStatus, "Проверить версию WIM и статус криптоподписи RSA-1024.");
        WIM.RegisterSlashCommand("version", printVersionStatus, "Проверить версию WIM и статус криптоподписи RSA-1024.");
        WIM.RegisterSlashCommand("update", function()
            WIM:CheckForUpdates(true);
            WIM:ShowUpdateLinkDialog(WIM:GetAvailableUpdateVersion());
        end, "Открыть окно со ссылкой на последний релиз WIM 3.3.5a.");
    end
end
