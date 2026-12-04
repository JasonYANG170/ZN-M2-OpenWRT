local cjson = require "cjson"
local utility = assert(loadfile(arg[1]))
arg = {}
-- Supply the PassWall API methods used by this fixture without loading router services.
package.loaded["luci.passwall.api"] = {
    get_app_version = function() return "" end,
    cleanEmptyTables = function(t) return next(t) and t or nil end,
    datatypes = {hostname = function() return false end}
}
utility()
local passwall = require "luci.passwall.util_xray"

-- RFC 7748 test public key. The example address is only used for parsing.
local public_key = "hSDwCYkwp1R0i33ctD73Wg2_Og0mOBr066SpjqqbTmo"
local flow = "xtls-rprx-vision"
local outbound = passwall.gen_outbound("ci", {
    type = "Xray",
    protocol = "vless",
    address = "192.0.2.1",
    port = "443",
    uuid = "00000000-0000-4000-8000-000000000001",
    transport = "raw",
    tls = "1",
    reality = "1",
    tls_serverName = "example.test",
    fingerprint = "chrome",
    reality_publicKey = public_key,
    reality_shortId = "0123456789abcdef",
    flow = flow
}, "reality-vision")

assert(outbound.protocol == "vless" and outbound.settings.flow == flow)
local stream = outbound.streamSettings
assert(stream.method == "raw" and stream.security == "reality")
assert(stream.realitySettings.publicKey == public_key)
assert(stream.realitySettings.shortId == "0123456789abcdef")
print(cjson.encode({outbounds = {outbound}}))
