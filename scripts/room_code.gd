class_name RoomCode
extends RefCounted
## Compact Base32 invite-code encoder/decoder packing IPv4 + UDP port + 12-bit room token + 5-bit checksum.
## Format: XXXX-XXXX-XXXXX (13 Crockford-style unambiguous chars, no 0/O/1/I).

const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" # 24 letters + 8 digits = 32 symbols
const OBF_MASK := [19, 7, 29, 11, 23, 5, 17, 31, 13, 2, 27, 9, 21]
const CODE_LENGTH := 13


static func encode(ip: String, port: int, token: int) -> String:
	var octets := _parse_ipv4(ip)
	if octets.is_empty():
		return ""
	if port < 1 or port > 65535:
		return ""
	var tok := clampi(token, 1, 4095)

	var o0: int = octets[0]
	var o1: int = octets[1]
	var o2: int = octets[2]
	var o3: int = octets[3]

	# 60 payload bits split cleanly into two positive 30-bit integers
	var hi: int = (o0 << 22) | (o1 << 14) | (o2 << 6) | (o3 >> 2)
	var lo: int = ((o3 & 3) << 28) | ((port & 0xFFFF) << 12) | (tok & 0xFFF)

	var raw_chunks: Array[int] = []
	for i in range(6):
		raw_chunks.append((hi >> ((5 - i) * 5)) & 31)
	for i in range(6):
		raw_chunks.append((lo >> ((5 - i) * 5)) & 31)
	raw_chunks.append(_compute_checksum(raw_chunks))

	var out := ""
	for i in range(CODE_LENGTH):
		var obf_val: int = (raw_chunks[i] ^ int(OBF_MASK[i])) & 31
		out += ALPHABET[obf_val]

	return "%s-%s-%s" % [out.substr(0, 4), out.substr(4, 4), out.substr(8, 5)]


static func decode(raw_code: String) -> Dictionary:
	var clean := raw_code.strip_edges().to_upper().replace("-", "").replace(" ", "").replace("_", "")
	if clean.length() != CODE_LENGTH:
		return {"ok": false, "error": "Código de sala inválido."}

	var chunks: Array[int] = []
	for i in range(CODE_LENGTH):
		var idx := ALPHABET.find(clean[i])
		if idx < 0:
			return {"ok": false, "error": "Código de sala inválido."}
		chunks.append((idx ^ int(OBF_MASK[i])) & 31)

	var payload_chunks: Array[int] = chunks.slice(0, 12)
	if _compute_checksum(payload_chunks) != chunks[12]:
		return {"ok": false, "error": "Código de sala incorreto."}

	var hi: int = 0
	for i in range(6):
		hi = (hi << 5) | chunks[i]
	var lo: int = 0
	for i in range(6):
		lo = (lo << 5) | chunks[6 + i]

	var o0: int = (hi >> 22) & 0xFF
	var o1: int = (hi >> 14) & 0xFF
	var o2: int = (hi >> 6) & 0xFF
	var o3: int = ((hi & 0x3F) << 2) | ((lo >> 28) & 0x3)
	var port: int = (lo >> 12) & 0xFFFF
	var token: int = lo & 0xFFF

	if port < 1 or port > 65535 or token < 1:
		return {"ok": false, "error": "Código de sala inválido."}

	return {
		"ok": true,
		"ip": "%d.%d.%d.%d" % [o0, o1, o2, o3],
		"port": port,
		"token": token,
		"error": "",
	}


static func pick_best_local_ipv4() -> String:
	var best_lan := ""
	var best_other := ""
	for addr in IP.get_local_addresses():
		var ip_str := String(addr).strip_edges()
		if ip_str.contains(":") or ip_str.is_empty():
			continue
		var octets := _parse_ipv4(ip_str)
		if octets.is_empty():
			continue
		if octets[0] == 127:
			continue
		# Skip APIPA link-local 169.254.x.x
		if octets[0] == 169 and octets[1] == 254:
			continue
		# Prefer classic LAN / VPN private ranges (192.168.x.x, 10.x.x.x, 172.16-31.x.x, 26.x.x.x, 100.64-127.x.x)
		var is_lan := (
			(octets[0] == 192 and octets[1] == 168)
			or octets[0] == 10
			or (octets[0] == 172 and octets[1] >= 16 and octets[1] <= 31)
			or octets[0] == 26
			or (octets[0] == 100 and octets[1] >= 64 and octets[1] <= 127)
		)
		if is_lan:
			if best_lan.is_empty() or (octets[0] == 192 and octets[1] == 168 and not best_lan.begins_with("192.168.")):
				best_lan = ip_str
		elif best_other.is_empty():
			best_other = ip_str

	if not best_lan.is_empty():
		return best_lan
	if not best_other.is_empty():
		return best_other
	return "127.0.0.1"


static func _parse_ipv4(ip: String) -> Array[int]:
	var parts := ip.strip_edges().split(".")
	if parts.size() != 4:
		return []
	var octets: Array[int] = []
	for p in parts:
		if not p.is_valid_int():
			return []
		var v := int(p)
		if v < 0 or v > 255:
			return []
		octets.append(v)
	return octets


static func _compute_checksum(chunks: Array[int]) -> int:
	var sum_acc: int = 0
	var xor_acc: int = 13
	for i in range(chunks.size()):
		sum_acc += chunks[i] * (i + 3)
		xor_acc = (xor_acc ^ ((chunks[i] + i) & 31)) & 31
	return ((sum_acc % 31) ^ xor_acc) & 31
