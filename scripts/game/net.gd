## t96u CO-OP PHASE 1: 2-player online co-op on Godot high-level multiplayer (ENetMultiplayerPeer, UDP).
## Host-authoritative: the host runs the whole world (Hong Shing crews, residents, Choi + Miller, liberation, the save).
## The client renders the static map itself (same data files), sends its own player state + hit claims, and shows
## replicated "ghosts" for every host NPC / resident within R_REL of it. Host validates every hit claim (alive target,
## range, line of sight, damage cap) and applies the damage; NPC fire at the client's puppet is sent back as h_hurt.
## Client never writes any save. Single-player: role == "" and nothing in here runs.
## CLI (after --):  --host[=port]  --join=ip[:port]  --name=NAME  --coopbot[=hold]  --netquit=s (client leaves)
##                  --hostquit=s (host quits)  --exit_on_menu (client quits when kicked back to the menu)  --netlog
extends Node
const FRAG = preload("res://scripts/game/frag.gd")
const PUPPET = preload("res://scripts/game/net_puppet.gd")
const GHOST = preload("res://scripts/game/net_ghost.gd")
const CIV = preload("res://scripts/game/civ.gd")
const DB = preload("res://scripts/game/weapons_db.gd")
const RAID = preload("res://scripts/game/raid.gd")
const PORT := 24565
const VER := "kad-coop-19"     # Shared breach timer and interior door warnings.
const NAMES := ["Jawn Wick", "Youngbol", "Wooder Ice", "Hoagie Mike", "Jimmies Joe", "Kenzo Bol", "Frankford Fran",
	"Septa Steve", "Wit' Whiz Wes", "Tastykake Tay", "Down the Shore Sal", "Broad St. Bully", "Gritty Gary", "Water Ice Wanda",
	"Allegheny Al", "Somerset Sam", "Cheesesteak Chuck", "Fishtown Frankie"]
const SNAP_DT := 1.0 / 15.0
const PS_DT := 1.0 / 30.0
const R_REL := 85.0          # client sees host NPCs / residents inside this radius
## t98u: the host now streams + simulates around BOTH players -> no leash (--leash=M brings a soft one back for tests)
const RESPAWN_S := 5.0       # both down -> back up together after this
const BLEED_S := 30.0        # down: the partner has this long to revive you, then you respawn beside them
const REVIVE_HOLD := 2.5     # hold [G] next to a downed partner
const REVIVE_R := 2.2
const RAID_JOIN_R := 40.0    # co-op raid: both players within this of the red door (the partner is pulled into the stack)
const REC := 12              # floats per ghost record

var main
var role := ""               # "" | "host" | "client"
var joining := false
var peer: ENetMultiplayerPeer
var port := PORT
var my_name := ""
var partner := ""            # the other player's name
var puppets := {}            # peer id -> net_puppet
var ghosts := {}             # client: nid -> net_ghost
var by_nid := {}             # host: nid -> node
var on_client := {}          # host: nid -> true (spawned on the client)
var next_nid := 1
var t_snap := 0.0
var t_ps := 0.0
var t_sync := 0.0
var t_lobby := 0.0
var t_leash := 0.0
var t_log := 0.0
var clock := 0.0
var sync_key := ""
var ready_c := false         # client: world rebuilt in client mode, accepting snapshots
var dead_t := -1.0
var lobby := {"upnp": "UPnP: TRYING TO OPEN THE PORT ON YOUR ROUTER...", "pub": "", "lan": ""}
var upnp: UPNP = null
var upnp_thread: Thread = null
var upnp_mapped := false
var http: HTTPRequest = null
var st := {"snap_tx": 0, "snap_rx": 0, "ps_tx": 0, "ps_rx": 0, "hit_ok": 0, "hit_rej": 0, "hurt": 0, "kills": 0,
	"ghosts_max": 0, "shots_rx": 0, "npcshots_rx": 0, "respawns": 0, "leash": 0, "bytes_snap": 0,
	"revives_given": 0, "revived": 0, "bleedouts": 0, "bothdown": 0, "pk_ok": 0, "pk_rej": 0, "raid_in": 0, "raid_out": 0, "raid_inputs": 0, "fx_rx": 0}
var bot_quit_done := false
var leash_max := 0.0
var both_t := -1.0
var rev_p := 0.0             # my progress reviving the partner
var rev_rx_t := -10.0        # clock of the last "being revived" progress from the partner
var rev_rx_p := 0.0
var t_rev := 0.0
var t_down := 0.0
var welcoming := false
var keep_puppets: Array = [] # [peer id, name] across a level rebuild (raid in / out)
var last_ws := {}            # client: latest host world / raids state (re-applied after a raid)
var last_rs := {}
var t_rsync := 0.0
var pk_pending := {}         # client: pickup id -> claim time

func _arg(k: String, def := "") -> String:
	return main._arg(k, def) if main else def

func active() -> bool: return role != ""
func is_host() -> bool: return role == "host"
func is_client() -> bool: return role == "client"
func coop_live() -> bool:     ## a second player is (or is about to be) in this world
	return role == "client" or (role == "host" and not puppets.is_empty())
func puppet_list() -> Array:
	var a: Array = []
	for k in puppets:
		if is_instance_valid(puppets[k]): a.append(puppets[k])
	return a
func ghost_list() -> Array:
	var a: Array = []
	for k in ghosts:
		if is_instance_valid(ghosts[k]): a.append(ghosts[k])
	return a

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	my_name = _arg("name", NAMES[randi() % NAMES.size()])
	leash_max = float(_arg("leash", "0"))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)

func _exit_tree() -> void:
	close()
	if upnp_thread and upnp_thread.is_started(): upnp_thread.wait_to_finish()
	upnp_thread = null

# ------------------------------------------------------------------ session
func host(p := PORT) -> int:
	close()
	port = p
	peer = ENetMultiplayerPeer.new()
	if main.args.has("bindlocal"): peer.set_bind_ip("127.0.0.1")     # tests: loopback only (no firewall prompt)
	var err := peer.create_server(port, 1)
	if err != OK:
		print("NETHOST_FAIL port=%d err=%d" % [port, err])
		peer = null
		if main and main.hud: main.hud.say("CAN'T HOST - PORT %d IS BUSY" % port, 4.0)
		return err
	multiplayer.multiplayer_peer = peer
	role = "host"
	var lan: Array = []
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.split(".")[1]) >= 16 and int(a.split(".")[1]) <= 31):
			lan.append(a)
	lobby.lan = ("%s:%d" % [lan[0], port]) if not lan.is_empty() else ""
	lobby.upnp = "UPnP: TRYING TO OPEN THE PORT ON YOUR ROUTER..."
	if not main.args.has("noupnp"):
		upnp_thread = Thread.new()
		upnp_thread.start(_upnp_job.bind(port))
	else:
		lobby.upnp = "UPnP: SKIPPED (--noupnp)"
	print("NETHOST port=%d name=%s lan=%s" % [port, my_name, lobby.lan])
	return OK

func join(addr: String, p := PORT) -> void:
	close()
	var ip := addr
	if not addr.is_valid_ip_address():
		ip = IP.resolve_hostname(addr, IP.TYPE_IPV4)
	if ip == "":
		_fail_msg("CAN'T FIND %s" % addr.to_upper()); return
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, p)
	if err != OK:
		_fail_msg("CAN'T CONNECT (ERROR %d)" % err); peer = null; return
	multiplayer.multiplayer_peer = peer
	joining = true
	port = p
	print("NETJOIN %s:%d (%s) name=%s" % [addr, p, ip, my_name])

func close() -> void:
	if upnp_mapped and upnp:
		upnp.delete_port_mapping(port, "UDP")
		upnp_mapped = false
		print("NETUPNP unmapped %d" % port)
	if peer:
		multiplayer.multiplayer_peer = null
		peer.close()
		peer = null
	for k in puppets:
		if is_instance_valid(puppets[k]): puppets[k].queue_free()
	puppets.clear()
	for k in ghosts:
		if is_instance_valid(ghosts[k]): ghosts[k].queue_free()
	ghosts.clear()
	on_client.clear(); by_nid.clear(); peer_ready.clear()
	role = ""; joining = false; ready_c = false; partner = ""; dead_t = -1.0; both_t = -1.0; keep_puppets.clear(); pk_pending.clear()
	if main and main.level and main.level.world: main.level.world.net_client = false

func _fail_msg(m: String) -> void:
	print("NETFAIL ", m)
	joining = false
	if main and main.hud: main.hud.coop_status = m
	if main and main.args.has("exit_on_menu"):
		main.get_tree().quit()

func _upnp_job(p: int) -> void:
	var u := UPNP.new()
	var res := {"ok": false, "msg": "", "ext": ""}
	var err := u.discover(2000, 2, "InternetGatewayDevice")
	if err != UPNP.UPNP_RESULT_SUCCESS:
		res.msg = "NO UPnP ROUTER ANSWERED"
	elif u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		res.msg = "ROUTER HAS UPnP TURNED OFF"
	else:
		var e2 := u.add_port_mapping(p, p, "Kensington After Dark co-op", "UDP", 0)
		if e2 == UPNP.UPNP_RESULT_SUCCESS:
			res.ok = true
			res.ext = u.query_external_address()
		else:
			res.msg = "ROUTER REFUSED THE PORT (CODE %d)" % e2
	call_deferred("_upnp_done", res, u)

func _upnp_done(res: Dictionary, u: UPNP) -> void:
	if upnp_thread and upnp_thread.is_started(): upnp_thread.wait_to_finish()
	upnp_thread = null
	if role != "host":
		if res.ok: u.delete_port_mapping(port, "UDP")
		return
	upnp = u
	if res.ok:
		upnp_mapped = true
		lobby.upnp = "UPnP: PORT %d OPEN ON YOUR ROUTER" % port
		lobby.pub = "%s:%d" % [res.ext, port]
	else:
		lobby.upnp = "UPnP FAILED: %s" % res.msg
		_public_ip()
	print("NETUPNP ok=%s msg=%s ext=%s" % [str(res.ok), res.msg, res.ext])

func _public_ip() -> void:      # UPnP fallback: still show the public address (it needs a forward / tunnel to work)
	if http != null: return
	http = HTTPRequest.new(); http.timeout = 4.0
	add_child(http)
	http.request_completed.connect(func(r, code, _h, body):
		if r == HTTPRequest.RESULT_SUCCESS and code == 200:
			var ipx: String = body.get_string_from_utf8().strip_edges()
			if ipx.is_valid_ip_address(): lobby.pub = "%s:%d  - CLOSED: USE PLAYIT.GG (OR FORWARD UDP %d)" % [ipx, port, port]
		http.queue_free(); http = null)
	if http.request("https://api.ipify.org") != OK:
		http.queue_free(); http = null

# ------------------------------------------------------------------ connection events
func _on_peer_connected(id: int) -> void:
	print("NETPEER_CONNECTED ", id)

func _on_peer_disconnected(id: int) -> void:
	if role != "host": return
	var nm: String = partner
	if puppets.has(id):
		if is_instance_valid(puppets[id]): puppets[id].queue_free()
		puppets.erase(id)
	on_client.clear()
	peer_ready.erase(id)
	partner = ""
	print("NETPEER_LEFT id=%d name=%s" % [id, nm])
	if main and main.hud: main.hud.say("%s LEFT - YOU'RE ROLLIN' SOLO" % nm.to_upper(), 3.5)

func _on_connected() -> void:
	print("NETCONNECTED")
	c_hello.rpc_id(1, my_name, VER)

func _on_failed() -> void:
	_fail_msg("COULDN'T REACH THE HOST - CHECK THE ADDRESS / PORT")
	close()

func _on_server_gone() -> void:
	print("NETHOST_GONE")
	close()
	if main: main.coop_back_to_menu("THE HOST LEFT THE GAME")

@rpc("any_peer", "call_remote", "reliable", 0)
func c_hello(nm: String, ver: String) -> void:
	if role != "host": return
	var id := multiplayer.get_remote_sender_id()
	if ver != VER or not puppets.is_empty() or main.level == null or main.level.world == null or main.menu_on or main.mode != "open":
		print("NETREJECT id=%d ver=%s" % [id, ver])
		h_reject.rpc_id(id, "HOST ISN'T READY (OR VERSION MISMATCH)" if ver == VER else "VERSION MISMATCH - UPDATE YOUR GAME")
		return
	if nm == my_name:
		var alt: Array = NAMES.filter(func(x): return x != my_name)
		nm = alt[randi() % alt.size()]
	partner = nm
	var pl = main.level.player
	var pos: Vector3 = _beside(pl.global_position, pl.yaw)
	var pp = PUPPET.new()
	main.level.add_child(pp)
	pp.setup(main.level, id, nm, pos)
	puppets[id] = pp
	on_client.clear()
	var W = main.level.world
	h_welcome.rpc_id(id, my_name, nm, pos, pl.yaw, W.blocks.to_save(), _rsave(W))
	print("NETPEER_JOINED id=%d name=%s at=(%.1f,%.1f)" % [id, nm, pos.x, pos.z])
	main.hud.say("%s JOINED - LET'S GET IT" % nm.to_upper(), 3.5)

@rpc("authority", "call_remote", "reliable", 0)
func h_reject(msg: String) -> void:
	_fail_msg(msg)
	close()

@rpc("authority", "call_remote", "reliable", 0)
func h_welcome(hname: String, you: String, pos: Vector3, yaw: float, wsave: Dictionary, rsave: Dictionary) -> void:
	joining = false
	role = "client"
	partner = hname
	my_name = you
	last_ws = wsave; last_rs = rsave
	print("NETWELCOME host=%s me=%s" % [hname, you])
	welcoming = true
	await main.coop_client_start(pos, yaw)
	welcoming = false
	var W = main.level.world
	W.blocks.from_save(wsave)
	if W.raids: W.raids.from_save(rsave)
	if W.missions: W.missions.from_save(rsave.get("ms", {}))
	main.level.hud.mm_seen = -1
	var hp = PUPPET.new()
	main.level.add_child(hp)
	hp.setup(main.level, 1, hname, pos + Vector3(1.5, 0, 0))
	puppets[1] = hp
	ready_c = true
	c_ready.rpc_id(1)          # host starts the entity stream only now (nothing gets lost during the rebuild)

var peer_ready := {}
@rpc("any_peer", "call_remote", "reliable", 0)
func c_ready() -> void:
	if role != "host": return
	var id := multiplayer.get_remote_sender_id()
	peer_ready[id] = true
	on_client.clear()
	sync_key = ""
	print("NETPEER_READY ", id)
	_pk_all(id)

static func _beside(p: Vector3, yaw: float) -> Vector3:
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	return p + right * 1.6 + Vector3(0, 0.05, 0)

# ------------------------------------------------------------------ per frame
func _process(dt: float) -> void:
	if role == "" and not joining: return
	clock += dt
	if role == "": return
	var L = main.level if main else null
	if L == null or L.player == null or main.raid_busy: return
	if role == "client" and not ready_c: return
	var pl = L.player
	# my player -> the other side (30 Hz)
	t_ps -= dt
	if t_ps <= 0.0 and _has_link():
		t_ps = PS_DT
		x_pstate.rpc(_pack_player(pl))
		st.ps_tx += 1
	if role == "host":
		_host_tick(dt, L)
	else:
		_client_tick(dt, L)
	_death_tick(L, dt)
	t_lobby -= dt
	if t_lobby <= 0.0:
		t_lobby = 0.5
		_lobby_text(L)
	if main.args.has("netlog"):
		t_log -= dt
		if t_log <= 0.0:
			t_log = 5.0
			var mp = puppet_list()[0].global_position if not puppet_list().is_empty() else Vector3.ZERO
			var ae := 0
			for n in (ghost_list() if role == "client" else L.npcs):
				if n.team == "enemy" and not n.dead: ae += 1
			var Wn = L.world
			print("NETSCENE role=%s sc=%d raids_cleared=%d liberated=%d seen=%d sh_done=%d chunks=%d people=%d npcs=%d" % [role, scene_code(), Wn.raids.n_cleared() if Wn and Wn.raids else -1, Wn.blocks.counts().liberated if Wn else -1, Wn.blocks.seen.size() if Wn else -1, Wn.raids.sh_done.size() if Wn and Wn.raids else -1,
				Wn.live.size() if Wn else -1, Wn.pop.people.size() if Wn and Wn.pop else -1, L.npcs.filter(func(n): return is_instance_valid(n) and not n.dead).size()])
			print("NETSTAT role=%s t=%.0f %s ghosts=%d puppets=%d hp=%.0f dead=%s fps=%.0f me=(%.1f,%.1f,%.1f) mate=(%.1f,%.1f,%.1f) enemies_alive=%d bot=%s" % [role, clock, JSON.stringify(st), ghosts.size(), puppets.size(), pl.hp, str(pl.dead), Engine.get_frames_per_second(), pl.global_position.x, pl.global_position.y, pl.global_position.z, mp.x, mp.y, mp.z, ae, JSON.stringify(pl.bot.stats) if pl.bot and "stats" in pl.bot and pl.bot.stats is Dictionary else "-"])
	if main.args.has("netquit") and role == "client" and clock > float(_arg("netquit")) and not bot_quit_done:
		bot_quit_done = true
		print("NETQUIT client leaving at t=%.1f" % clock)
		close()
		main.coop_back_to_menu("YOU LEFT THE GAME")
	if main.args.has("hostquit") and role == "host" and clock > float(_arg("hostquit")) and not bot_quit_done:
		bot_quit_done = true
		print("NETHOSTQUIT t=%.1f" % clock)
		main.get_tree().quit()

func _has_link() -> bool:
	return peer != null and (role == "client" or not puppets.is_empty())

func _pack_player(pl) -> PackedFloat32Array:
	var a = pl.actor
	var flags := 0
	if pl.dead: flags |= 1
	if pl.crouched: flags |= 2
	if pl.in_cover: flags |= 4
	if pl.vault_t >= 0.0: flags |= 8
	if pl.slide_t >= 0.0: flags |= 16
	if a.reloading(): flags |= 32
	if pl.ads > 0.5: flags |= 64
	if pl.is_on_floor(): flags |= 128
	flags |= clampi(pl.frags, 0, FRAG.CAPACITY) << 8
	var p: Vector3 = pl.global_position
	var el_time: float = pl.level.world.transit.clock if pl.level.world else -1.
	return PackedFloat32Array([p.x, p.y, p.z, pl.yaw, pl.body_yaw, pl.pitch, pl.velocity.x, pl.velocity.y, pl.velocity.z,
		a.crouch_target, a.raise_target, a.sprint_target, a.slide_target, a.aim_pitch, float(pl.gi), pl.hp, float(flags), float(a.blind), a.lean, float(scene_code()),
		pl.cover_n.x, pl.cover_n.z, 1.0 if pl.cover_low else 0.0, el_time])

## t98u: which scene this machine shows (0 open world, 1+N row house K-0NN) - the partner's puppet only shows in the same one
func scene_code() -> int:
	if main == null or main.mode != "raid": return 0
	var id := String(RAID.cfg.get("id", "K-000"))
	return 1 + int(id.substr(2)) if id.length() > 2 else 1

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func x_pstate(d: PackedFloat32Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role == "client": id = 1
	if puppets.has(id) and is_instance_valid(puppets[id]):
		if role == "client" and d.size()>23 and d[23]>=0 and main.level and main.level.world:
			# Late joiners get the host timetable. Ignore normal packet jitter.
			var el = main.level.world.transit
			if absf(wrapf(d[23]-el.clock,-el.LEG,el.LEG))>.25: el.clock = d[23]
		puppets[id].push(d)
		st.ps_rx += 1

# ------------------------------------------------------------------ host: snapshots + world sync
func _host_tick(dt: float, L) -> void:
	if puppets.is_empty(): return
	var pid: int = puppets.keys()[0]
	var pp = puppets[pid]
	if not is_instance_valid(pp) or not peer_ready.has(pid): return
	t_snap -= dt
	if t_snap <= 0.0:
		t_snap = SNAP_DT
		_snap(pid, pp, L)
	t_sync -= dt
	if t_sync <= 0.0 and L.world:
		t_sync = 1.0
		_sync(pid, L)
	t_rsync -= dt / maxf(Engine.time_scale, 0.05)
	if t_rsync <= 0.0:
		t_rsync = 0.2
		var s = L.stealth
		h_stealth.rpc_id(pid, s.active, s.status, s.progress, s.bearing, s.lure_left, s.warned(pp.global_position))
		if L.raid and RAID.cfg.get("coop", false):
			h_raidst.rpc_id(pid, L.raid.pack_state())

func _nid(n) -> int:
	if not n.has_meta("nid"):
		n.set_meta("nid", next_nid); by_nid[next_nid] = n; next_nid += 1
	return int(n.get_meta("nid"))

func _snap(pid: int, pp, L) -> void:
	var cpos: Vector3 = pp.global_position
	var cand: Array = []
	for n in L.npcs:
		if is_instance_valid(n) and not n.is_dummy: cand.append(n)
	if L.world and L.world.pop:
		for c in L.world.pop.people:
			if is_instance_valid(c): cand.append(c)
	var data := PackedFloat32Array()
	var spawn: Array = []
	var seen := {}
	for n in cand:
		if n.global_position.distance_to(cpos) > R_REL: continue
		var id := _nid(n)
		seen[id] = true
		var civ: bool = n is CIV
		if not on_client.has(id):
			on_client[id] = true
			spawn.append([id, 1 if civ else 0, n.model_name, "" if civ else n.gun_id, n.team])
		var a = n.actor
		var p: Vector3 = n.global_position
		var yaw: float = n.yaw if civ else n.body_yaw
		var v: Vector3 = n.vel if civ else n.velocity
		var flags := 0
		if a.dead: flags |= 1
		if n.dead: flags |= 32
		if n.aware(): flags |= 2
		if not civ:
			if n.lookout: flags |= 64
			if n.raid_npc: flags |= 128
			if n.can_ambush(): flags |= 256
		if a.frozen: flags |= 4
		flags |= (int(a.blind) & 3) << 3
		var extra: float = float(_pose_idx(a.civ_pose)) if civ else a.lean
		data.append_array(PackedFloat32Array([float(id), p.x, p.y, p.z, yaw, v.x, v.z, a.crouch_target, a.raise_target, a.aim_pitch, float(flags), extra]))
	var gone := PackedInt32Array()
	for id in on_client.keys():
		if not seen.has(id):
			gone.append(id); on_client.erase(id)
	if not spawn.is_empty():
		h_spawn.rpc_id(pid, spawn)
		if main.args.has("netlog"): print("NETSPAWN ", spawn.map(func(x): return "%d:%s:%s" % [x[0], x[2], x[4]]))
	if not gone.is_empty(): h_despawn.rpc_id(pid, gone)
	var step := REC * 24                 # <= 1152 bytes per packet: stays under the ENet MTU (no fragmentation)
	var ko := 0
	while ko < data.size() or ko == 0:
		h_snap.rpc_id(pid, data.slice(ko, ko + step))
		ko += step
		if data.is_empty(): break
	st.snap_tx += 1
	st.bytes_snap = data.size() * 4
	for kk in by_nid.keys():
		if not is_instance_valid(by_nid[kk]): by_nid.erase(kk)

static func _pose_idx(pose: Dictionary) -> int:
	if pose.is_empty(): return 0
	var all := [CIV.HUNCH, CIV.REACH, CIV.FLAIL, CIV.COWERP, CIV.SITP, CIV.TALK]
	for i in all.size():
		if pose == all[i]: return i + 1
	return 1

func _sync(pid: int, L) -> void:
	var W = L.world
	var man := {}
	for id in W.strong.st:
		var e: Dictionary = W.strong.st[id]
		if e.manned: man[id] = [W.strong.alive(id), e.alarm]
	var ws: Dictionary = W.blocks.to_save()
	var rs: Dictionary = _rsave(W)
	var key := str(hash(JSON.stringify(ws) + JSON.stringify(rs)))
	if key != sync_key:
		sync_key = key
		h_sync.rpc_id(pid, man, ws, rs)
	else:
		h_sync.rpc_id(pid, man, {}, {})

@rpc("authority", "call_remote", "reliable", 0)
func h_sync(man: Dictionary, ws: Dictionary, rs: Dictionary) -> void:
	if not ws.is_empty():
		last_ws = ws; last_rs = rs
	if not ready_c: return
	var W = main.level.world
	if not ws.is_empty():
		last_ws = ws; last_rs = rs
	if W == null: return
	W.strong.remote_manned = man
	if not ws.is_empty():
		W.blocks.from_save(ws)
		if W.raids and not rs.is_empty(): W.raids.from_save(rs)
		if W.missions and not rs.is_empty():
			W.missions.from_save(rs.get("ms", {}), true)
			W.missions.remote = rs.get("mc", {})
			W.missions.remote_drive = rs.get("mv", {})
			W.missions.remote_lt = int(rs.get("lt", -1))
		main.level.hud.mm_seen = -1

@rpc("authority", "call_remote", "reliable", 0)
func h_spawn(list: Array) -> void:
	if not ready_c: return
	for e in list:
		var id: int = e[0]
		if ghosts.has(id) and is_instance_valid(ghosts[id]): continue
		var g = GHOST.new()
		main.level.add_child(g)
		g.setup(main.level, id, int(e[1]), e[2], e[3], e[4])
		ghosts[id] = g
	st.ghosts_max = maxi(st.ghosts_max, ghosts.size())

@rpc("authority", "call_remote", "reliable", 0)
func h_despawn(ids: PackedInt32Array) -> void:
	for id in ids:
		if ghosts.has(id):
			if is_instance_valid(ghosts[id]): ghosts[id].queue_free()
			ghosts.erase(id)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func h_snap(data: PackedFloat32Array) -> void:
	if not ready_c: return
	st.snap_rx += 1
	var now := Time.get_ticks_msec() / 1000.0
	var i := 0
	while i + REC <= data.size():
		var id := int(data[i])
		var g = ghosts.get(id)
		if g != null and is_instance_valid(g): g.push(now, data.slice(i + 1, i + REC))
		i += REC

# ------------------------------------------------------------------ shots / hits / damage
# The client supplies aim only. Inventory, origin, damage and credit belong to the host.
func request_frag(direction: Vector3) -> void:
	if ready_c and _has_link(): c_frag.rpc_id(1, direction)

@rpc("any_peer", "call_remote", "reliable", 0)
func c_frag(direction: Vector3) -> void:
	if role != "host" or main.level == null: return
	var sid := multiplayer.get_remote_sender_id()
	var pp = puppets.get(sid)
	if not is_instance_valid(pp): return
	var blocked := false
	if pp.has_data and not pp.dead and pp.frags > 0 and clock >= pp.frag_ready and direction.is_finite() and direction.is_normalized():
		pp.frag_ready = clock + 0.5
		if main.level.throw_frag(pp, direction):
			pp.frags -= 1
			pp.actor.throw_t = 0.24
		else: blocked = true
	h_frag_stock.rpc_id(sid, pp.frags, blocked)

@rpc("authority", "call_remote", "reliable", 0)
func h_frag_stock(count: int, blocked := false) -> void:
	if not ready_c: return
	main.level.player.frags = count
	if blocked: main.level.hud.say("THROW BLOCKED   /   FRAG KEPT", 1.1)

func frag_thrown(id: int, start: Vector3, motion: Vector3, host_throw: bool) -> void:
	if _has_link(): h_frag.rpc(id, start, motion, host_throw)

@rpc("authority", "call_remote", "reliable", 0)
func h_frag(id: int, start: Vector3, motion: Vector3, host_throw: bool) -> void:
	if not ready_c: return
	if host_throw and puppets.has(1): puppets[1].actor.throw_t = 0.24
	main.level.spawn_frag(null if host_throw else main.level.player, id, start, motion, true)

func frag_burst(id: int, pos: Vector3, hits: Array) -> void:
	if _has_link(): h_frag_burst.rpc(id, pos, hits)

@rpc("authority", "call_remote", "reliable", 0)
func h_frag_burst(id: int, pos: Vector3, hits: Array) -> void:
	if not ready_c: return
	var L = main.level
	var frag = L.get_node_or_null("Frag_%d" % id)
	if frag: frag.queue_free()
	L.FRAG.effect(L, pos)
	L.FRAG.credit(L, hits)

## local player fired (player.gd _shoot): the partner sees the tracer, flash and hears it
func local_shot(mz: Vector3, end: Vector3, sfx: String) -> void:
	if _has_link(): x_shot.rpc(mz, end, sfx)

@rpc("any_peer", "call_remote", "reliable", 1)
func x_shot(mz: Vector3, end: Vector3, sfx: String) -> void:
	var L = main.level
	if L == null or L.fx == null: return
	st.shots_rx += 1
	var id := multiplayer.get_remote_sender_id()
	if role == "client": id = 1
	var pp = puppets.get(id)
	if pp != null and is_instance_valid(pp):
		pp.show_shot(sfx in DB.SUPPRESSED_SFX)
		mz = pp.muzzle()
	if sfx in DB.SUPPRESSED_SFX:
		L.audio.play3d(sfx + "_quiet", mz, -10.0, 0.05)
	else:
		if role == "host" and is_instance_valid(pp): L.notify_shot(pp.global_position, 45.0, pp, mz, end)
		L.fx.tracer(mz, end, 0.05)
		L.audio.play3d(sfx + "_shot", mz, -1.0, 0.05)

## host NPC fired (npc.gd _fire_at): the client sees it if it's near
func npc_shot(n, mz: Vector3, end: Vector3, sfx: String) -> void:
	if role != "host" or puppets.is_empty(): return
	var pid: int = puppets.keys()[0]
	var pp = puppets[pid]
	if not is_instance_valid(pp) or mz.distance_to(pp.global_position) > R_REL + 10.0: return
	h_npcshot.rpc_id(pid, _nid(n), mz, end, sfx)

@rpc("authority", "call_remote", "unreliable", 1)
func h_npcshot(id: int, mz: Vector3, end: Vector3, sfx: String) -> void:
	if not ready_c: return
	st.npcshots_rx += 1
	var L = main.level
	var g = ghosts.get(id)
	if g != null and is_instance_valid(g):
		g.show_shot()
		mz = g.muzzle(mz)
	L.fx.tracer(mz, end, 0.07)
	var far: bool = L.cam.global_position.distance_to(mz) > 22.0
	L.audio.play3d(sfx + ("_shot_far" if far else "_shot"), mz, -2.0 if not far else 0.0, 0.08)
	# near miss whiz
	var cp: Vector3 = L.cam.global_position
	var seg := end - mz
	if seg.length_squared() > 0.01:
		var tt: float = clamp((cp - mz).dot(seg) / seg.length_squared(), 0.0, 1.0)
		if (mz + seg * tt).distance_to(cp) < 3.0: L.audio.play3d("whiz", mz + seg * tt, -4.0, 0.15)

## client: a ghost was hit locally -> claim it, the host decides
func claim_hit(id: int, dmg: float, dir: Vector3, head: bool, melee: bool, quiet: bool) -> void:
	if role == "client" and peer: c_hit.rpc_id(1, id, dmg, dir, head, melee, quiet)

@rpc("any_peer", "call_remote", "reliable", 0)
func c_hit(id: int, dmg: float, dir: Vector3, head: bool, melee: bool, quiet: bool) -> void:
	if role != "host": return
	var sid := multiplayer.get_remote_sender_id()
	var pp = puppets.get(sid)
	var n = by_nid.get(id)
	var why := ""
	if pp == null or not is_instance_valid(pp) or pp.dead or not pp.has_data: why = "shooter"
	elif n == null or not is_instance_valid(n) or n.dead: why = "target"
	else:
		var d: float = pp.global_position.distance_to(n.global_position)
		var cap: float = 999.0 if (melee and d < 3.0) else (110.0 * 2.6)
		if d > (3.0 if melee else 230.0): why = "range"
		elif dmg > cap or dmg <= 0.0: why = "dmg"
		elif melee and not n is CIV:
			var delta: Vector3 = n.global_position - pp.global_position
			var horizontal := Vector3(delta.x, 0, delta.z)
			var ray := PhysicsRayQueryParameters3D.create(pp.global_position + Vector3.UP, n.chest(), 1)
			if horizontal.length() > 2.2 or absf(delta.y) > 1.2: why = "range"
			elif main.level.get_world_3d().direct_space_state.intersect_ray(ray): why = "los"
			elif dmg > 55 and (not n.can_ambush() or n.facing().dot(horizontal.normalized()) <= 0.3): why = "ambush"
		elif not melee:
			var b: Vector3 = n.global_position + Vector3(0, 1.1, 0)
			var chest: Vector3 = pp.global_position + Vector3(0, 1.4, 0)
			var origin: Vector3 = preload("res://scripts/game/player.gd").cleared_origin(main.level.get_world_3d().direct_space_state, chest, b - chest, pp.cover_n, pp.cover_low, float(pp.actor.lean), pp.ads, [pp.get_rid()], RID(), pp.yaw)
			var q := PhysicsRayQueryParameters3D.create(origin, b, 1)
			q.exclude = [pp.get_rid()]
			var r: Dictionary = main.level.get_world_3d().direct_space_state.intersect_ray(q)
			if not r.is_empty() and (r.position as Vector3).distance_to(b) > 1.4: why = "los"
	if why != "":
		st.hit_rej += 1
		if main.args.has("netlog"): print("NETHIT_REJECT id=%d why=%s" % [id, why])
		return
	var killed: bool = n.take_damage(dmg, dir.normalized(), head, pp, melee, quiet)
	main.level.fx.puff(n.global_position + Vector3(0, 1.62 if head else 1.1, 0), "blood", -dir.normalized())
	st.hit_ok += 1
	if killed: st.kills += 1
	h_hitconf.rpc_id(sid, id, dmg, head, killed)

@rpc("authority", "call_remote", "reliable", 0)
func h_hitconf(id: int, dmg: float, head: bool, killed: bool) -> void:
	if not ready_c: return
	var L = main.level
	st.hit_ok += 1
	var g = ghosts.get(id)
	if killed:
		st.kills += 1
		L.player.stats.kills += 1
		L.audio.play("kill", -3)
		if g != null and is_instance_valid(g): L.hud.hitmark(g.global_position + Vector3(0, 1.5, 0), dmg, head, true)

func warn_sniper(id: int, source: Vector3) -> void:
	if is_host() and puppets.has(id): h_sniper_spotted.rpc_id(id, source)

@rpc("authority", "call_remote", "reliable", 0)
func h_sniper_spotted(source: Vector3) -> void:
	if ready_c: main.level.hud.sniper_spotted(source)

## host NPC hit the client's puppet
func hurt_peer(id: int, dmg: float, from: Vector3) -> void:
	if role == "host" and puppets.has(id): h_hurt.rpc_id(id, dmg, from)

@rpc("authority", "call_remote", "reliable", 0)
func h_hurt(dmg: float, from: Vector3) -> void:
	if not ready_c: return
	st.hurt += 1
	main.level.player.take_damage(dmg, from)

# ------------------------------------------------------------------ t98u down / revive / bleed-out / respawn
## down: your partner has BLEED_S to get to you and hold [G] (REVIVE_HOLD) -> back up at half health where you fell.
## Bleed-out -> respawn beside the partner (phase-1 rule). Both down at once -> both back up after RESPAWN_S at the
## host's spawn (open world: the map spawn, a raid: the stack on the front door).
func on_local_dead() -> void:
	dead_t = clock
	rev_rx_t = -10.0
	print("NETDOWN role=%s t=%.1f" % [role, clock])

func _mate():
	var a := puppet_list()
	return a[0] if not a.is_empty() and a[0].has_data else null

func _death_tick(L, dt: float) -> void:
	var pl = L.player
	var mate = _mate()
	# --- me reviving the partner
	if not pl.dead and mate != null and mate.dead and pl.global_position.distance_to(mate.global_position) < REVIVE_R:
		var hold: bool = (pl.bot == null and Input.is_action_pressed("use")) or (pl.bot != null and "revive_hold" in pl.bot and pl.bot.revive_hold)
		if hold:
			rev_p += dt / maxf(Engine.time_scale, 0.05)
			t_rev -= dt
			if t_rev <= 0.0:
				t_rev = 0.1
				x_revprog.rpc(rev_p / REVIVE_HOLD)
			L.hud.say("REVIVING %s  %d%%" % [partner.to_upper(), int(100.0 * minf(1.0, rev_p / REVIVE_HOLD))], 0.3)
			if rev_p >= REVIVE_HOLD:
				rev_p = 0.0
				x_revive.rpc()
				st.revives_given += 1
				L.hud.say("%s IS BACK UP" % partner.to_upper(), 2.0)
				print("NETREVIVE_GIVE role=%s t=%.1f" % [role, clock])
		else:
			rev_p = 0.0
			t_down -= dt
			if t_down <= 0.0:
				t_down = 1.0
				L.hud.say("%s IS DOWN - HOLD [G] TO REVIVE" % partner.to_upper(), 1.1)
	else:
		rev_p = 0.0
	# --- me down
	if not pl.dead:
		dead_t = -1.0; both_t = -1.0
		return
	if dead_t < 0.0: dead_t = clock
	var both: bool = mate == null or mate.dead or not _has_link()
	if both:
		if both_t < 0.0:
			both_t = clock
			st.bothdown += 1
			print("NETBOTHDOWN role=%s t=%.1f" % [role, clock])
		var left := RESPAWN_S - (clock - both_t)
		t_down -= dt
		if t_down <= 0.0:
			t_down = 1.0
			L.hud.say(("BOTH DOWN - REGROUPING IN %d" % ceili(left)) if mate != null else ("YOU'RE DOWN - BACK UP IN %d" % ceili(left)), 1.1)
		if left <= 0.0: _respawn(L, null, "both")
		return
	both_t = -1.0
	var bleed := float(_arg("bleed", str(BLEED_S)))
	var left2 := bleed - (clock - dead_t)
	t_down -= dt
	if t_down <= 0.0:
		t_down = 1.0
		var being: bool = clock - rev_rx_t < 0.5
		L.hud.say(("%s IS REVIVING YOU  %d%%" % [partner.to_upper(), int(rev_rx_p * 100.0)]) if being else ("DOWN - BLEEDING OUT %d  -  %s CAN REVIVE YOU (HOLD G)" % [ceili(left2), partner.to_upper()]), 1.1)
	if left2 <= 0.0 and clock - rev_rx_t > 0.5:
		st.bleedouts += 1
		_respawn(L, mate, "bleedout")

func _respawn(L, mate, why: String) -> void:
	var pl = L.player
	var to: Vector3
	if mate != null and not mate.dead: to = _beside(mate.global_position, mate.yaw)
	elif L.raid: to = L.raid.G(L.raid.CLIENT_STACK if role == "client" else Vector3(-0.75, 0.05, 1.15))
	elif L.world:
		var sp: Array = L.world.W.spawn
		to = Vector3(sp[0], 0.05, sp[1]) + (Vector3(1.6, 0, 0) if role == "client" else Vector3.ZERO)
	else: to = pl.global_position
	revive(pl, to)
	dead_t = -1.0; both_t = -1.0
	st.respawns += 1
	L.hud.say("BACK IN IT", 2.0)
	print("NETRESPAWN role=%s why=%s at=(%.1f,%.1f)" % [role, why, to.x, to.z])

@rpc("any_peer", "call_remote", "unreliable", 1)
func x_revprog(p: float) -> void:
	rev_rx_t = clock; rev_rx_p = p

@rpc("any_peer", "call_remote", "reliable", 0)
func x_revive() -> void:
	var L = main.level if main else null
	if L == null or L.player == null or not L.player.dead: return
	var pl = L.player
	revive(pl, pl.global_position + Vector3(0, 0.05, 0), false)
	pl.hp = 50.0
	dead_t = -1.0; both_t = -1.0
	st.revived += 1
	L.hud.say("%s GOT YOU UP" % partner.to_upper(), 2.0)
	print("NETREVIVED role=%s t=%.1f" % [role, clock])

static func revive(pl, to: Vector3, resupply := true) -> void:
	pl.hp = 100.0
	pl.dead = false
	pl.actor.dead = false
	pl.actor.frozen = false
	pl.actor.model.rotation = Vector3.ZERO
	pl.actor.model.position = Vector3.ZERO
	pl.velocity = Vector3.ZERO
	pl.global_position = to
	pl.reset_physics_interpolation()
	if not resupply: return
	pl.frags = FRAG.CAPACITY
	for g in pl.guns:            # a respawn is a full resupply (a revive is not)
		g.reserve = maxi(g.reserve, int(g.d.reserve))
		g.ammo = int(g.d.mag)

func _client_tick(_dt: float, L) -> void:
	var host_p = puppets.get(1)
	if host_p == null or not is_instance_valid(host_p) or L.player.dead or not host_p.has_data: return
	if leash_max <= 0.0: return      # t98u: no leash (the host streams around both players)
	var d: float = L.player.global_position.distance_to(host_p.global_position)
	t_leash -= _dt
	if d > leash_max:
		revive_keep(L.player, _beside(host_p.global_position, host_p.yaw))
		st.leash += 1
		L.hud.say("TOO FAR FROM %s - REGROUPED" % partner.to_upper(), 2.5)
	elif d > leash_max * 0.7 and t_leash <= 0.0:
		t_leash = 3.0
		L.hud.say("STAY WITH %s (%.0f M)" % [partner.to_upper(), d], 2.0)

static func revive_keep(pl, to: Vector3) -> void:
	pl.velocity = Vector3.ZERO
	pl.global_position = to
	pl.reset_physics_interpolation()

# ------------------------------------------------------------------ t98u level rebuilds (raid in / out): partner puppets
## live in the level -> remember them, rebuild them in the new level; ghosts are dropped (the host re-sends them after
## the client says c_ready again).
func on_rebuild_begin() -> void:
	if role == "": return
	keep_puppets.clear()
	for k in puppets:
		var pp = puppets[k]
		keep_puppets.append([k, pp.pname if is_instance_valid(pp) else partner])
	puppets.clear()
	ghosts.clear()
	on_client.clear(); by_nid.clear()
	pk_pending.clear()
	if role == "client": ready_c = false
	else: peer_ready.clear()

func on_rebuild_end() -> void:
	if role == "" or main.level == null: return
	for e in keep_puppets:
		var pp = PUPPET.new()
		main.level.add_child(pp)
		pp.setup(main.level, int(e[0]), String(e[1]), main.level.player.global_position + Vector3(1.5, 0, 0))
		pp.visible = false
		puppets[int(e[0])] = pp
	keep_puppets.clear()
	if role == "client" and not welcoming:
		ready_c = true
		c_ready.rpc_id(1)

# ------------------------------------------------------------------ t98u host messages on both screens
func say_all(t: String, d: float) -> void:
	if role == "host" and _has_link(): h_say.rpc(t, d)

@rpc("authority", "call_remote", "reliable", 0)
func h_say(t: String, d: float) -> void:
	if main and main.level and main.level.hud: main.level.hud.say(t, d)

# ------------------------------------------------------------------ t98u CO-OP ROW HOUSE RAIDS
## Rule: either player at the red door presses [G] / [F] -> the raid starts only if BOTH are alive and within
## RAID_JOIN_R (40 m) of that door; then both fade into the house and start in the stack with Choi + Miller, and either
## one fires the breach (G charge + bang + slow-mo / F kick). Host runs the guards; the client sees ghosts.
func raid_gate(id: String, who_pos: Vector3) -> String:
	if main.args.has("raidgo_nogate"): return ""      # test hook (--raidseq hops across the map)
	var L = main.level
	var P = L.world.prov(id)          # t108u: row house or block mission
	var r = P.by_id[id]
	var door: Vector3 = P.door_pos(r)
	var mate = _mate()
	if mate == null: return "WAIT FOR %s TO LOAD IN" % partner.to_upper()
	if L.player.dead or mate.dead: return "NOBODY GOES IN WHILE ONE OF YOU IS DOWN"
	var dh: float = Vector2(L.player.global_position.x - door.x, L.player.global_position.z - door.z).length()
	var dm: float = Vector2(mate.global_position.x - door.x, mate.global_position.z - door.z).length()
	var what: String = "RED DOOR" if P == L.world.raids else "DOOR"
	if dh > RAID_JOIN_R: return "%s: GET WITHIN %d M OF THE %s (%d M OUT)" % [my_name.to_upper(), int(RAID_JOIN_R), what, int(dh)]
	if dm > RAID_JOIN_R: return "%s: GET WITHIN %d M OF THE %s (%d M OUT)" % [partner.to_upper(), int(RAID_JOIN_R), what, int(dm)]
	return ""

## client at a red door
func request_raid(id: String, how: String, entry: String) -> void:
	if role == "client" and peer: c_raid_req.rpc_id(1, id, how, entry)

@rpc("any_peer", "call_remote", "reliable", 0)
func c_raid_req(id: String, how: String, entry := "front") -> void:
	if role != "host" or main.raid_busy or main.mode != "open" or (main.level and main.level.raid): return
	print("NETRAID_REQ from client %s %s" % [id, how])
	main.enter_raid(id, how, entry)

## host: going in -> tell the client which house (cfg) first
func raid_go(cfg: Dictionary) -> void:
	if role != "host" or not _has_link(): return
	st.raid_in += 1
	var pid: int = puppets.keys()[0]
	h_raid_go.rpc_id(pid, cfg)

@rpc("authority", "call_remote", "reliable", 0)
func h_raid_go(cfg: Dictionary) -> void:
	st.raid_in += 1
	print("NETRAID_GO %s" % cfg.get("id", "?"))
	main.client_enter_raid(cfg)

## host: back out to the block (cleared / left / pulled out) -> client rebuilds the open world beside the host's stoop spot
func raid_out(res: Dictionary, pos: Vector3, yaw: float) -> void:
	if role != "host" or not _has_link(): return
	st.raid_out += 1
	h_raid_out.rpc_id(puppets.keys()[0], res, _beside(pos, yaw), yaw)

@rpc("authority", "call_remote", "reliable", 0)
func h_raid_out(res: Dictionary, pos: Vector3, yaw: float) -> void:
	st.raid_out += 1
	print("NETRAID_OUT %s cleared=%s" % [res.get("id", "?"), str(res.get("cleared", false))])
	main.client_exit_raid(pos, yaw)

## client [G] / [F] inside the raid -> host applies it at the partner's position
func raid_input(kind: String, p: Vector3, fwd: Vector3) -> void:
	if role == "client" and peer:
		st.raid_inputs += 1
		c_raid_in.rpc_id(1, kind, p, fwd)

@rpc("any_peer", "call_remote", "reliable", 0)
func c_raid_in(kind: String, p: Vector3, fwd: Vector3) -> void:
	if role != "host" or main.level == null: return
	var pp = puppets.get(multiplayer.get_remote_sender_id())
	if pp == null or not is_instance_valid(pp) or pp.dead or not pp.has_data: return
	if kind == "LURE":
		var ok: bool = main.level.stealth.lure(pp, fwd)
		if main.args.has("netlog"): print("NETLURE ",ok," ",pp.global_position," ",fwd," ",main.level.stealth.status)
		return
	if main.level.raid == null: return
	if pp.global_position.distance_to(p) > 2.5: p = pp.global_position      # trust the host's view of the partner
	st.raid_inputs += 1
	print("NETRAID_INPUT %s at=(%.1f,%.1f,%.1f)" % [kind, p.x, p.y, p.z])
	var R = main.level.raid
	if kind in ["USE", "PEEK"]: R.use(p, kind == "PEEK")
	elif kind == "KICK":
		var d = R.near_door(p, 1.9)
		if d != null and not d.open: R.kick_door(d, p)

func raid_fx(kind: String, i: int) -> void:
	if role == "host" and _has_link(): h_raidfx.rpc_id(puppets.keys()[0], kind, i)

func retake_fx(origin: Vector3, landing: Vector3, popped: bool) -> void:
	if role == "host" and _has_link(): h_retake_fx.rpc_id(puppets.keys()[0], origin, landing, popped)

@rpc("authority", "call_remote", "reliable", 0)
func h_retake_fx(origin: Vector3, landing: Vector3, popped: bool) -> void:
	if not ready_c or not main.level or not main.level.raid: return
	var r = main.level.raid
	if popped: r.retake.flash.pop(r, landing)
	else: r.retake.flash.launch(r, origin, landing)

@rpc("authority", "call_remote", "reliable", 0)
func h_raidfx(kind: String, i: int) -> void:
	if not ready_c or main.level.raid == null: return
	st.fx_rx += 1
	if kind == "BOOM": main.level.raid.fx_boom(i)
	elif kind == "TRAP": main.level.raid.fx_trap(i)
	elif kind == "KICK": main.level.raid.fx_kick(i)

## t109u phase 3: host one-shot sound at a spot (dog growl / bark) -> the client hears it too
func sfx_at(n: String, p: Vector3, db := 0.0) -> void:
	if role == "host" and _has_link(): h_sfx.rpc_id(puppets.keys()[0], n, p, db)

var sfx_logged := 0
@rpc("authority", "call_remote", "unreliable", 1)
func h_sfx(n: String, p: Vector3, db: float) -> void:
	if not ready_c or main.level == null: return
	main.level.audio.play3d(n, p, db, 0.08)
	if main.args.has("netlog") and sfx_logged < 6:
		sfx_logged += 1; print("NETSFX %s at=(%.1f,%.1f)" % [n, p.x, p.z])

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func h_stealth(active: bool, status: String, progress: float, bearing: Vector3, cooldown: float, warned: bool) -> void:
	if not ready_c or main.level == null: return
	var s = main.level.stealth
	s.remote_active = active
	s.remote_warned = warned
	s.status = status
	s.progress = progress
	s.bearing = bearing
	s.lure_left = cooldown

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func h_raidst(stt: Dictionary) -> void:
	if not ready_c or main.level == null or main.level.raid == null: return
	main.level.raid.apply_state(stt)

## t108u: raids save + block missions (save + the live courier crew count) ride in the same dict (old keys untouched)
func _rsave(W) -> Dictionary:
	var rs: Dictionary = W.raids.to_save() if W.raids else {}
	if W.missions:
		rs["ms"] = W.missions.to_save()
		rs["mc"] = W.missions.live_info()
		rs["mv"] = W.missions.car_info()
		rs["lt"] = W.missions.lt_info()
	return rs

## client stands on a courier package -> host checks + completes (shared progress)
func mis_carhit(key: String) -> void:
	if role == "client" and peer: c_mis_car.rpc_id(1, key)

@rpc("any_peer", "call_remote", "unreliable_ordered", 0)
func c_mis_car(key: String) -> void:
	if role != "host" or main.level == null or main.level.world == null or main.level.world.missions == null: return
	main.level.world.missions.car_hit(key)

func mis_claim(id: String) -> void:
	if role == "client" and peer: c_mis_pk.rpc_id(1, id)

@rpc("any_peer", "call_remote", "reliable", 0)
func c_mis_pk(id: String) -> void:
	if role != "host" or main.level == null or main.level.world == null or main.level.world.missions == null: return
	var pp = puppets.get(multiplayer.get_remote_sender_id())
	if pp == null or not is_instance_valid(pp) or pp.dead: return
	print("NETMIS_CLAIM %s" % id)
	main.level.world.missions.claim_from(id, pp.global_position)

# ------------------------------------------------------------------ t98u pickups (host-validated)
func pickup_new(id: int, p: Vector3, kind: String) -> void:
	if role == "host" and _has_link() and not peer_ready.is_empty(): h_pk.rpc_id(puppets.keys()[0], id, p, kind)

func pickup_gone(id: int) -> void:
	if role == "host" and _has_link(): h_pkgone.rpc_id(puppets.keys()[0], id)

func _pk_all(pid: int) -> void:
	for pk in main.level.pickups: h_pk.rpc_id(pid, pk[3], pk[1], pk[2])

@rpc("authority", "call_remote", "reliable", 0)
func h_pk(id: int, p: Vector3, kind: String) -> void:
	if ready_c: main.level.remote_pickup(id, p, kind)

@rpc("authority", "call_remote", "reliable", 0)
func h_pkgone(id: int) -> void:
	if ready_c: main.level.remove_pickup(id)

func claim_pickup(id: int) -> void:
	if role != "client" or peer == null: return
	if pk_pending.has(id) and clock - float(pk_pending[id]) < 1.5: return
	pk_pending[id] = clock
	c_pk.rpc_id(1, id)

@rpc("any_peer", "call_remote", "reliable", 0)
func c_pk(id: int) -> void:
	if role != "host": return
	var sid := multiplayer.get_remote_sender_id()
	var pp = puppets.get(sid)
	var L = main.level
	for pk in L.pickups:
		if pk[3] != id: continue
		if pp != null and is_instance_valid(pp) and not pp.dead and pp.has_data and (pk[1] as Vector3).distance_to(pp.global_position) < 3.5:
			if pk[2] == "ammo_crate": pp.frags = FRAG.CAPACITY
			L.remove_pickup(id)
			st.pk_ok += 1
			h_pkok.rpc_id(sid, id, pk[2])
			if main.args.has("netlog"): print("NETPICKUP ok id=%d kind=%s" % [id, pk[2]])
			return
		break
	st.pk_rej += 1
	if main.args.has("netlog"): print("NETPICKUP reject id=%d" % id)

@rpc("authority", "call_remote", "reliable", 0)
func h_pkok(id: int, kind: String) -> void:
	if not ready_c: return
	st.pk_ok += 1
	pk_pending.erase(id)
	main.level.remove_pickup(id)
	main.level.give_ammo(kind == "ammo_crate")
	print("NETPICKUP_GOT id=%d kind=%s" % [id, kind])

func ping_ms() -> int:
	if peer == null: return -1
	var pid: int = 1 if role == "client" else (puppets.keys()[0] if not puppets.is_empty() else -1)
	if pid < 0: return -1
	var pp := peer.get_peer(pid)
	return int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if pp else -1

func _lobby_text(L) -> void:
	var h = L.hud
	if role == "host" and puppets.is_empty():
		h.lobby_lines = ["CO-OP LOBBY  -  HOSTING ON PORT %d  (UDP)" % port, "YOU ARE  %s" % my_name.to_upper(), lobby.upnp,
			(("FRIEND JOINS  " if upnp_mapped else "PUBLIC  ") + lobby.pub) if lobby.pub != "" else "PUBLIC ADDRESS  -  CHECKING...",
			("SAME WI-FI  " + lobby.lan) if lobby.lan != "" else "", "SAME PC  127.0.0.1:%d" % port, "WAITING FOR YOUR PARTNER..."]
		h.lobby_lines = h.lobby_lines.filter(func(x): return x != "")
		h.coop_line = ""
	else:
		h.lobby_lines = []
		var pm := ping_ms()
		h.coop_line = ("CO-OP HOST  |  %s IS IN  |  %d MS" % [partner.to_upper(), pm]) if role == "host" else ("CO-OP  |  ROLLIN' WITH %s  |  %d MS" % [partner.to_upper(), pm])

# ------------------------------------------------------------------ test bot (--coopbot / --coopbot=hold)
class CoopBot:
	var net
	var hold := false
	var done := false
	var t := 0.0
	var fire_t := 0.0
	var tgt = null
	var think := 0.0
	var revive_hold := false
	var raid_t := 0.0
	var breach_done := false
	var down_done := false
	var tp_done := false
	var stats := {"shots": 0, "targets": 0, "loot_walks": 0}
	func _init(n, h: bool) -> void:
		net = n; hold = h
	func _targets(p) -> Array:
		if net.role == "client": return net.ghost_list()
		return p.level.npcs
	func _go(p, to: Vector3, dt: float, sprint := false) -> float:
		var R = p.level.raid
		var wp: Vector3 = R.nav_step(self, p.global_position, to) if R != null else to
		var v: Vector3 = wp - p.global_position; v.y = 0
		if v.length() < 0.1: return (to - p.global_position).length()
		p.yaw = lerp_angle(p.yaw, atan2(-v.x, -v.z), minf(1.0, dt * 8.0))
		p.pitch = lerpf(p.pitch, -0.1, minf(1.0, dt * 3.0))
		p.mv = Vector2(0, 1.0 if v.length() > 1.0 else 0.6)
		p.want_sprint = sprint
		return Vector2(to.x - p.global_position.x, to.z - p.global_position.z).length()
	func drive(p, dt: float) -> void:
		t += dt
		think -= dt
		p.mv = Vector2.ZERO; p.want_sprint = false
		revive_hold = false
		var A = net.main.args
		# far-apart perf test: jump to x,z at t (open world only)
		if A.has("coopbot_tp") and not tp_done and p.level.world:
			var q: Array = String(net.main._arg("coopbot_tp")).split("@")
			if t > (float(q[1]) if q.size() > 1 else 10.0):
				tp_done = true
				var xz: Array = String(q[0]).split(",")
				p.global_position = Vector3(float(xz[0]), 0.1, float(xz[1])); p.velocity = Vector3.ZERO
				p.reset_physics_interpolation()
				p.level.world.focus = p.global_position
				p.level.world._stream(true)          # ground first (the stream builds one chunk per frame otherwise)
				print("COOPBOT_TP at=(%s,%s) t=%.1f" % [xz[0], xz[1], t])
		# screenshot/test hook: take a lethal hit once at t (--coopbot_down=T)
		if A.has("coopbot_down") and not down_done and not p.dead and t > float(net.main._arg("coopbot_down")):
			down_done = true
			p.take_damage(999.0, p.global_position + Vector3(0, 0, -3))
			print("COOPBOT_DOWN t=%.1f" % t)
		# revive a downed partner first
		var mate = net._mate()
		if mate != null and mate.dead and not p.dead:
			var dm: float = _go(p, mate.global_position, dt, true)
			if dm < net.REVIVE_R * 0.8:
				p.mv = Vector2.ZERO; p.want_sprint = false
				revive_hold = true
			p.want_fire = false; p.want_aim = false
			return
		# co-op raid: the client bot walks up to the front door and fires the breach itself (--coopbot_breach=KICK@4 | USE@4)
		var R = p.level.raid
		if R != null:
			raid_t += dt
			if A.has("coopbot_breach") and not breach_done and R.phase < 2:
				var bq: Array = String(net.main._arg("coopbot_breach")).split("@")
				if raid_t > (float(bq[1]) if bq.size() > 1 else 3.0):
					var dd: float = _go(p, R.G(Vector3(-1.0, 0, 0.85)), dt)
					if dd < 0.5:
						p.mv = Vector2.ZERO
						breach_done = true
						var c: Vector3 = R.door_center(R.door_by["front"]) - p.global_position
						p.yaw = atan2(-c.x, -c.z)
						print("COOPBOT_BREACH %s t=%.1f" % [bq[0], raid_t])
						if bq[0] == "KICK": R.try_kick(p.global_position, Vector3(c.x, 0, c.z).normalized())
						else: R.use(p.global_position)
					return
		# t109u phase 3 test hook --coopbot_tackle: run the host's fleeing lieutenant down and tackle him (missions._client_tick)
		if A.has("coopbot_tackle") and p.level.world and p.level.world.missions:
			var lg = p.level.world.missions.client_lt()
			if lg != null:
				_go(p, lg.global_position, dt, true)
				p.want_fire = false; p.want_aim = false
				return
		# t109u phase 3 test hook --coopbot_car: shoot the courier car the host's crew is driving off in
		if A.has("coopbot_car") and p.level.world and p.level.world.missions:
			var cp = p.level.world.missions.bot_car()
			if cp != null and (cp as Vector3).distance_to(p.global_position) < 45.0:
				var vc: Vector3 = (cp as Vector3) - p.cam.global_position
				p.yaw = atan2(-vc.x, -vc.z); p.pitch = atan2(vc.y, Vector2(vc.x, vc.z).length())
				p.want_aim = true
				if t - fire_t > 0.14:
					fire_t = t; p.want_fire = true; p.press_fire(); stats.shots += 1
				return
		if think <= 0.0:
			think = 0.2
			tgt = null
			var bd := 38.0
			var eye: Vector3 = p.global_position + Vector3(0, 1.5, 0)
			for n in _targets(p):
				if not is_instance_valid(n) or n.dead or n.team != "enemy": continue
				var d: float = n.global_position.distance_to(p.global_position)
				if d > bd: continue
				var q := PhysicsRayQueryParameters3D.create(eye, n.global_position + Vector3(0, 1.2, 0), 1)
				if not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty(): continue
				bd = d; tgt = n
			if tgt != null: stats.targets += 1
			if A.has("coopbot_fire") and t < float(net.main._arg("coopbot_fire")): tgt = null
		if tgt != null and is_instance_valid(tgt) and not tgt.dead:
			var aimp: Vector3 = tgt.global_position + Vector3(0, 1.25 - 0.4 * float(tgt.actor.crouch), 0)
			var v: Vector3 = aimp - p.cam.global_position
			p.yaw = lerp_angle(p.yaw, atan2(-v.x, -v.z), minf(1.0, dt * 9.0))
			p.pitch = lerpf(p.pitch, atan2(v.y, Vector2(v.x, v.z).length()), minf(1.0, dt * 9.0))
			p.want_aim = true
			var on: bool = absf(wrapf(atan2(-v.x, -v.z) - p.yaw, -PI, PI)) < 0.06
			if on and t - fire_t > 0.14:
				fire_t = t
				p.want_fire = true
				p.press_fire()
				stats.shots += 1
			elif not on:
				p.want_fire = false
			return
		p.want_fire = false; p.want_aim = false
		if p.gun().ammo < int(p.gun().d.mag) / 2 and not p.actor.reloading(): p.press_reload()
		# loot: walk onto an ammo drop within 14 m (the client's claim goes to the host)
		if A.has("coopbot_loot"):
			var best = null; var bl := 14.0
			for pk in p.level.pickups:
				var dl: float = (pk[1] as Vector3).distance_to(p.global_position)
				if dl < bl: bl = dl; best = pk
			if best != null:
				_go(p, best[1], dt)
				stats.loot_walks += 1
				return
		if hold: return
		if mate == null: return
		if tp_done: return
		var dm2: float = mate.global_position.distance_to(p.global_position)
		if dm2 > (2.2 if R != null else 3.5):
			_go(p, mate.global_position, dt, dm2 > 9.0 and R == null)
