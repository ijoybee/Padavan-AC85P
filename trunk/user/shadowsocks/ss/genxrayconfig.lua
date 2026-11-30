local cjson = require "cjson"
local server_section = arg[1]
local proto = arg[2]
local local_port = arg[3] or "0"
local socks_port = arg[4] or "0"
local ssrindext = io.popen("dbus get ssconf_basic_json_" .. server_section)
local servertmp = ssrindext:read("*all")
local server = cjson.decode(servertmp)
local xray = {
	log = {
		-- error = "/var/ssrplus.log",
		loglevel = "warning"
	},
	-- 传入连接
	inbounds = {
		(local_port ~= "0") and {
			tag = "all-in",
			port = local_port,
			protocol = "dokodemo-door",
			settings = {
				network = proto,
				followRedirect = true
			},
			sniffing = {
				enabled = true,
				destOverride = { "http", "tls" }
			}
		} or nil,
	-- 开启 socks 代理
		(proto == "tcp" and socks_port ~= "0") and {
			protocol = "socks",
			port = socks_port,
			settings = {
				auth = "noauth",
				udp = true
			},
			sniffing = {
				enabled = true,
				destOverride = { "http", "tls" }
			}		
		} or nil,
	},
	-- 传出连接
	outbounds = {
		{
			protocol = "vless",
			settings = {
				vnext = {
					{
						address = server.server,
						port = tonumber(server.server_port),
						users = {
							{
								id = server.vmess_id,
								flow = server.flow,
								level = tonumber(server.alter_id),
								encryption = (server.security and server.security ~= "" and server.security ~= "zero") and server.security or "none"
							}
						}
					}
				}
			},
			-- 底层传输配置
			streamSettings = {
				sockopt = { mark = 256 },
				network = server.transport,
				security = (server.tls == '1') and "tls" or ((server.tls == '2') and "reality" or "none"),
				tlsSettings = (server.tls == '1') and 
				{
					show = false,
					fingerprint = server.tls_fp, 
					serverName=server.tls_host
				} or nil,

				xhttpSettings = (server.transport == 'xhttp') and
				{
					host = server.http_host,
					path = server.http_path,
					mode = (server.mode ~= '' ) and server.mode or 'auto'
				} or nil,

				realitySettings = (server.tls == '2') and
				{
					show = false,
					fingerprint = server.tls_fp,
					serverName = server.tls_host,
					publicKey = server.public_key,
					shortId = server.short_id,
					spiderX = server.spiderx
				} or nil,

				grpcSettings = (server.transport == "grpc") and {
					serviceName = server.service_name,
					multiMode = (server.multi_mode ~= "gun") and true or false
				} or nil,

				kcpSettings = (server.transport == "kcp") and {
					mtu = tonumber(server.mtu),
					tti = tonumber(server.tti),
					uplinkCapacity = tonumber(server.uplink_capacity),
					downlinkCapacity = tonumber(server.downlink_capacity),
					congestion = (server.congestion == "1") and true or false,
					readBufferSize = tonumber(server.read_buffer_size),
					writeBufferSize = tonumber(server.write_buffer_size),
					header = {
						type = server.kcp_guise
					}
				} or nil,
				wsSettings = (server.transport == "ws") and {
    				path = server.ws_path,
    				host = server.ws_host
				} or nil,
				httpupgradeSettings = (server.transport == "httpupgrade") and {
    				path = server.ws_path,
   	 				host = server.ws_host
				} or nil,
				httpSettings = (server.transport == "h2") and (server.tls == '1') and {
					path = server.h2_path,
					host = server.h2_host
				} or ((server.transport == "h2") and (server.tls == '2') and {
					read_idle_timeout = 60,
					health_check_timeout = 20
				} or nil),
				quicSettings = (server.transport == "quic") and {
					security = server.quic_security,
					key = server.quic_key,
					header = {
						type = server.quic_guise
					}
				} or nil
			},
			tag = "proxy"
		},
		-- 额外传出连接
		{
			protocol = "freedom",
			tag = "direct"
		},
		{
			protocol =  "blackhole",
			tag = "block"
		}
	}
}

local method = server.encrypt_method_ss

if server.type == "ss" and (
    method == "2022-blake3-aes-128-gcm" or
    method == "2022-blake3-aes-256-gcm" or
    method == "2022-blake3-chacha20-poly1305"
) then
    xray.outbounds[1] = {
        protocol = "shadowsocks",
        settings = {
            servers = {{
                address = server.server,
                port = tonumber(server.server_port),
                method = method,
                password = server.password
            }}
        },
        streamSettings = {
            sockopt = { mark = 256 }
        },
        tag = "proxy"
    }

    if proto == "udp" and xray.inbounds[1] then
        xray.inbounds[1].streamSettings = {
            sockopt = { tproxy = "tproxy" }
        }
    end

    if local_port == "0" and xray.inbounds[2] then
        xray.inbounds = { xray.inbounds[2] }
    end
end
print(cjson.encode(xray))
