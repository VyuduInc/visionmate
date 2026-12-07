/* Visionmate data layer.
 *
 * If window.VM_CONFIG has Supabase keys, the app runs LIVE:
 *   - email-OTP sign in (no passwords)
 *   - state loads from Postgres into the app's `S` shape
 *   - save() also pushes changes back (write-through, debounced)
 *   - chat polls for new messages while a thread is open
 *
 * With no keys it does nothing and the app stays in demo mode (localStorage).
 */
window.VM = window.VM || {};
VM.db = (() => {
  const cfg = window.VM_CONFIG || {};
  const enabled = !!(cfg.supabaseUrl && cfg.supabaseAnonKey && window.supabase);
  let sb = null, user = null, pushTimer = null, msgPoller = null;
  const synced = { msgs: {} };   // personId -> count of my messages already in DB

  // A photo row -> renderable spec. Descriptors pass through; real files become
  // URLs — public for headshots, time-limited signed URL for the private
  // `living` bucket (refreshed on every load, gated by storage RLS).
  const resolvePhoto = async (p) => {
    const cap = p.caption || "", status = p.status === "approved" ? "ok" : "review";
    if (p.meta && Object.keys(p.meta).length) return { ...p.meta, cap, status };
    if (!p.storage_path) return null;
    if (p.storage_path.startsWith("art:")) {
      try { return { ...JSON.parse(p.storage_path.slice(4)), cap, status }; }
      catch (e) { return null; }
    }
    const bucket = p.kind === "headshot" ? "headshots" : "living";
    let url = null;
    if (bucket === "headshots") {
      url = sb.storage.from(bucket).getPublicUrl(p.storage_path).data?.publicUrl;
    } else {
      const { data } = await sb.storage.from(bucket).createSignedUrl(p.storage_path, 86400);
      url = data && data.signedUrl;
    }
    return url ? { src: url, path: p.storage_path, alt: cap, cap, status } : null;
  };

  const photosToSpecs = async (rows) =>
    (await Promise.all((rows || []).map(async r =>
      ({ spec: await resolvePhoto(r), kind: r.kind, position: r.position, owner_id: r.owner_id })
    ))).filter(x => x.spec);

  const pinImg = (r) => {
    if (r.kind !== "photo") return null;
    if (Object.keys(r.meta || {}).length) return r.meta;
    if (r.image_path) return { src: sb.storage.from("pins").getPublicUrl(r.image_path).data?.publicUrl, path: r.image_path };
    return { s: "house" };
  };

  const rowToPin = (r) => ({
    id: r.id, cat: r.category, img: pinImg(r),
    title: r.title, note: r.note || "", r: r.aspect || 1,
  });

  const profileToPerson = (p, pins, tl, photoSpecs, support, interest) => ({
    id: p.id, name: p.name, age: p.age, city: p.city || "", gender: p.gender || "",
    seeking: p.seeking ? p.seeking[0].toUpperCase() + p.seeking.slice(1) : "Everyone",
    headline: p.headline || "", bio: p.bio || "",
    headshots: photoSpecs.filter(x => x.kind === "headshot").sort((a, b) => a.position - b.position).map(x => x.spec),
    living: photoSpecs.filter(x => x.kind === "living").sort((a, b) => a.position - b.position)
      .map(x => ({ ...x.spec, cap: x.spec.cap || "", status: x.spec.status })),
    prompts: p.prompts || [], music: p.music,
    money: p.money_badge, detail: p.money_details || [], moneyNote: p.money_note || "",
    goals: p.goals_badge, goalsNote: p.goals_note || "",
    showMoney: p.show_money, showGoals: p.show_goals,
    clauses: (({ note, ...rest }) => rest)(p.clauses || {}),
    clauseNote: (p.clauses || {}).note || "",
    showClauses: p.show_clauses !== false,
    bring: p.bring || [],
    nonneg: (p.nonneg || {}).items || [],
    nonnegNote: (p.nonneg || {}).note || "",
    showBring: p.show_bring !== false, showNonNeg: p.show_nonneg !== false,
    pins: (pins || []).sort((a, b) => a.position - b.position).map(rowToPin),
    timeline: { best: (tl || []).filter(t => t.track === "best"), worst: (tl || []).filter(t => t.track === "worst") },
    support: support || 0, interest: interest || 0, reply: "",
  });

  const specToPhotoRow = (spec, kind, i) => {
    const cap = spec.cap || "";
    const clean = { ...spec }; delete clean.cap; delete clean.status; delete clean.path;
    const stored = spec.path || (spec.src && spec.src.startsWith("data:") ? null : spec.src);
    return {
      kind, position: i, caption: cap,
      status: kind === "headshot" ? "approved" : (spec.status === "ok" ? "approved" : "pending"),
      storage_path: stored || "art:" + JSON.stringify(clean),
      meta: stored ? {} : clean,
    };
  };

  /* ---------- auth ---------- */
  async function boot() {
    if (!enabled) return;
    sb = window.supabase.createClient(cfg.supabaseUrl, cfg.supabaseAnonKey);
    const { data } = await sb.auth.getSession();
    user = data.session && data.session.user;
    sb.auth.onAuthStateChange((_e, s) => { user = s && s.user; });
  }
  const needsAuth = () => enabled && !user;

  async function sendCode(email) {
    const { error } = await sb.auth.signInWithOtp({ email, options: { shouldCreateUser: true } });
    return error ? error.message : null;
  }
  async function verifyCode(email, token) {
    const { data, error } = await sb.auth.verifyOtp({ email, token, type: "email" });
    if (error) return error.message;
    user = data.user; return null;
  }
  async function signInPassword(email, password) {
    const { data, error } = await sb.auth.signInWithPassword({ email, password });
    if (error) return error.message;
    user = data.user; return null;
  }
  async function signInOAuth(provider) {
    await sb.auth.signInWithOAuth({ provider, options: { redirectTo: location.origin + location.pathname } });
  }
  async function signOut() { await sb.auth.signOut(); user = null; location.hash = ""; location.reload(); }

  /* ---------- photo upload ---------- */
  async function uploadPhoto(blob, kind) {
    const path = `${user.id}/${Date.now()}.jpg`;
    const bucket = kind === "headshot" ? "headshots" : kind === "living" ? "living" : "pins";
    const { error } = await sb.storage.from(bucket).upload(path, blob, { contentType: "image/jpeg" });
    if (error) return { error: error.message };
    let url;
    if (bucket === "living") url = (await sb.storage.from(bucket).createSignedUrl(path, 86400)).data?.signedUrl;
    else url = sb.storage.from(bucket).getPublicUrl(path).data?.publicUrl;
    return { path, url };
  }

  /* ---------- pull ---------- */
  async function loadInto(S) {
    if (!user) return false;
    const uid = user.id;

    const [meRes, subsInRes, subsOutRes, passesRes, convsRes, blocksRes, reportsRes] = await Promise.all([
      sb.from("profiles").select("*").eq("id", uid).maybeSingle(),
      sb.from("subscriptions").select("*").eq("owner_id", uid),
      sb.from("subscriptions").select("owner_id,type,note").eq("subscriber_id", uid),
      sb.from("passes").select("passed_id").eq("passer_id", uid),
      sb.from("conversations").select("*").or(`owner_id.eq.${uid},member_id.eq.${uid}`),
      sb.from("blocks").select("blocked_id").eq("blocker_id", uid),
      sb.from("reports").select("reported_id,reason,note,created_at").eq("reporter_id", uid),
    ]);

    if (!meRes.data) return false;  // no profile yet -> onboarding flow

    const me = meRes.data;
    const [myPins, myTl, myPhotos] = await Promise.all([
      sb.from("pins").select("*").eq("owner_id", uid),
      sb.from("timeline_entries").select("*").eq("owner_id", uid),
      sb.from("photos").select("*").eq("owner_id", uid),
    ]);
    const myp = profileToPerson(me, myPins.data, myTl.data, await photosToSpecs(myPhotos.data), 0, 0);
    Object.assign(S.me, myp, {
      role: me.role || "user",
      banned: !!me.banned,
      suspendedUntil: me.suspended_until ? new Date(me.suspended_until).getTime() : 0,
      banReason: me.ban_reason || "",
    });
    S.myPins = myp.pins;
    S.myTimeline = myp.timeline;

    // people: discoverable boards minus me
    const { data: peopleRows } = await sb.from("discoverable_profiles").select("*").neq("id", uid);
    const ids = (peopleRows || []).map(p => p.id);
    let related = { pins: [], tl: [], photoSpecs: [], sup: {} };
    if (ids.length) {
      const [pins, tl, photos, sups] = await Promise.all([
        sb.from("pins").select("*").in("owner_id", ids),
        sb.from("timeline_entries").select("*").in("owner_id", ids),
        sb.from("photos").select("*").in("owner_id", ids).eq("status", "approved"),
        sb.from("subscriptions").select("owner_id,type").in("owner_id", ids).eq("type", "support"),
      ]);
      (sups.data || []).forEach(s => { related.sup[s.owner_id] = (related.sup[s.owner_id] || 0) + 1; });
      const specs = await photosToSpecs(photos.data);
      related = { pins: pins.data, tl: tl.data, photoSpecs: specs, sup: related.sup };
    }
    S.people = (peopleRows || []).map(p => profileToPerson(
      p,
      related.pins.filter(x => x.owner_id === p.id),
      related.tl.filter(x => x.owner_id === p.id),
      related.photoSpecs.filter(x => x.owner_id === p.id),
      related.sup[p.id], 0
    ));

    // my outgoing subs + incoming subscriber list
    S.mySubs = {}; S.subNotes = {};
    (subsOutRes.data || []).forEach(s => { S.mySubs[s.owner_id] = s.type; if (s.note) S.subNotes[s.owner_id] = s.note; });
    S.subscribers = (subsInRes.data || []).map(s => ({
      id: s.subscriber_id, type: s.type, note: s.note || "",
      when: new Date(s.created_at).toLocaleDateString(),
    }));
    // load a subscriber who isn't in the discoverable set (incomplete board etc.)
    const ensurePerson = async (id) => {
      if (S.people.find(p => p.id === id)) return;
      const { data: p } = await sb.from("profiles").select("*").eq("id", id).maybeSingle();
      if (!p) return;
      const [pp, pt, ph] = await Promise.all([
        sb.from("pins").select("*").eq("owner_id", id),
        sb.from("timeline_entries").select("*").eq("owner_id", id),
        sb.from("photos").select("*").eq("owner_id", id).eq("status", "approved"),
      ]);
      S.people.push(profileToPerson(p, pp.data, pt.data, await photosToSpecs(ph.data), 0, 0));
    };
    for (const s of S.subscribers) await ensurePerson(s.id);

    S.passed = (passesRes.data || []).map(r => ({ id: r.passed_id, type: "interest", note: "", when: "" }));
    S.blocked = (blocksRes.data || []).map(r => r.blocked_id);
    S.reports = (reportsRes.data || []).map(r => ({ id: r.reported_id, reason: r.reason, note: r.note || "", when: r.created_at }));
    synced.reports = S.reports.length;
    S.acceptedBy = (convsRes.data || []).filter(c => c.member_id === uid).map(c => c.owner_id);

    // chats: map conversations + messages back to {personId: [{f,x}]}
    S.chats = {};
    const convByPerson = {};
    for (const c of convsRes.data || []) {
      const other = c.owner_id === uid ? c.member_id : c.owner_id;
      convByPerson[other] = c.id;
    }
    const convIds = Object.values(convByPerson);
    if (convIds.length) {
      const { data: msgs } = await sb.from("messages").select("*").in("conversation_id", convIds).order("created_at");
      for (const [personId, cid] of Object.entries(convByPerson)) {
        const list = (msgs || []).filter(m => m.conversation_id === cid)
          .map(m => ({ f: m.sender_id === uid ? "me" : "them", x: m.body, t: new Date(m.created_at).getTime() }));
        S.chats[personId] = list;
        synced.msgs[personId] = list.filter(m => m.f === "me").length;
      }
    }
    S._convs = convByPerson;
    return true;
  }

  /* ---------- push (write-through from save()) ---------- */
  function push(S) {
    if (!enabled || !user) return;
    clearTimeout(pushTimer);
    pushTimer = setTimeout(() => syncNow(S).catch(console.error), 400);
  }

  async function syncNow(S) {
    const uid = user.id;
    const m = S.me;
    await sb.from("profiles").upsert({
      id: uid, name: m.name, age: m.age, city: m.city, gender: m.gender,
      seeking: (m.seeking || "everyone").toLowerCase(), headline: m.headline, bio: m.bio,
      money_badge: m.money, money_details: m.detail || [], money_note: m.moneyNote,
      goals_badge: m.goals, goals_note: m.goalsNote,
      show_money: m.showMoney !== false, show_goals: m.showGoals !== false,
      prompts: m.prompts || [], music: m.music || null,
      clauses: m.clauses && Object.keys(m.clauses).some(k => m.clauses[k]) ? { ...m.clauses, note: m.clauseNote || null } : null,
      show_clauses: m.showClauses !== false,
      bring: m.bring && m.bring.length ? m.bring : null,
      nonneg: (m.nonneg && m.nonneg.length) || m.nonnegNote ? { items: m.nonneg || [], note: m.nonnegNote || null } : null,
      show_bring: m.showBring !== false, show_nonneg: m.showNonNeg !== false,
    });

    // my board content: replace-all (nothing references these rows)
    await Promise.all([
      sb.from("pins").delete().eq("owner_id", uid),
      sb.from("timeline_entries").delete().eq("owner_id", uid),
      sb.from("photos").delete().eq("owner_id", uid),
    ]);
    if (S.myPins.length) await sb.from("pins").insert(S.myPins.map((p, i) => ({
      owner_id: uid, category: p.cat, kind: p.img ? "photo" : "note",
      title: p.title, note: p.note || null, aspect: p.r || 1, position: i,
      image_path: p.img ? (p.img.path || (p.img.src && !p.img.src.startsWith("data:") ? p.img.src : null)) : null,
      meta: p.img && !p.img.src && !p.img.path ? p.img : {},
    })));
    const tlRows = ["best", "worst"].flatMap(track =>
      (S.myTimeline[track] || []).map((t, i) => ({
        owner_id: uid, track, year_label: t.w, title: t.t,
        note: t.n || null, plan: t.p || null, position: i,
      })));
    if (tlRows.length) await sb.from("timeline_entries").insert(tlRows);
    const photoRows = [
      ...(m.headshots || []).map((s, i) => specToPhotoRow(s, "headshot", i)),
      ...(m.living || []).map((s, i) => specToPhotoRow(s, "living", i)),
    ].map(r => ({ ...r, owner_id: uid }));
    if (photoRows.length) await sb.from("photos").insert(photoRows);

    // my outgoing subscriptions (support|interest + optional note)
    const wanted = Object.entries(S.mySubs);
    const { data: cur } = await sb.from("subscriptions").select("owner_id,type").eq("subscriber_id", uid);
    const curMap = Object.fromEntries((cur || []).map(r => [r.owner_id, r.type]));
    for (const [oid, type] of wanted) {
      if (curMap[oid] !== type) {
        await sb.from("subscriptions").upsert({
          subscriber_id: uid, owner_id: oid, type,
          note: (S.subNotes || {})[oid] || null,
        });
      }
    }
    const wantedIds = new Set(wanted.map(([id]) => id));
    const stale = (cur || []).filter(r => !wantedIds.has(r.owner_id));
    if (stale.length) await sb.from("subscriptions").delete()
      .eq("subscriber_id", uid).in("owner_id", stale.map(r => r.owner_id));

    // passes: source of truth is S.passed
    const passIds = (S.passed || []).map(s => s.id);
    const { data: curPasses } = await sb.from("passes").select("passed_id").eq("passer_id", uid);
    const curSet = new Set((curPasses || []).map(r => r.passed_id));
    const add = passIds.filter(id => !curSet.has(id)).map(id => ({ passer_id: uid, passed_id: id }));
    const del = (curPasses || []).filter(r => !passIds.includes(r.passed_id)).map(r => r.passed_id);
    if (add.length) await sb.from("passes").insert(add);
    if (del.length) await sb.from("passes").delete().eq("passer_id", uid).in("passed_id", del);

    // blocks: replace-diff like passes
    const blockedIds = S.blocked || [];
    const { data: curBlocks } = await sb.from("blocks").select("blocked_id").eq("blocker_id", uid);
    const curB = new Set((curBlocks || []).map(r => r.blocked_id));
    const addB = blockedIds.filter(id => !curB.has(id)).map(id => ({ blocker_id: uid, blocked_id: id }));
    const delB = (curBlocks || []).filter(r => !blockedIds.includes(r.blocked_id)).map(r => r.blocked_id);
    if (addB.length) await sb.from("blocks").insert(addB);
    if (delB.length) await sb.from("blocks").delete().eq("blocker_id", uid).in("blocked_id", delB);

    // reports: append-only; push any not yet sent
    const sentR = synced.reports || 0;
    if ((S.reports || []).length > sentR) {
      const rows = S.reports.slice(sentR).map(r => ({
        reporter_id: uid, reported_id: r.id,
        reason: ["spam","content","harass","under18","other"].includes(r.reason) ? r.reason : "other",
        note: (r.note || "").slice(0, 500) || null,
      }));
      const { error } = await sb.from("reports").insert(rows);
      if (!error) synced.reports = S.reports.length;
    }

    // conversations + new outgoing messages
    for (const [personId, list] of Object.entries(S.chats || {})) {
      const mine = list.filter(x => x.f === "me");
      const sent = synced.msgs[personId] || 0;
      if (mine.length <= sent) continue;
      let cid = (S._convs || {})[personId];
      if (!cid) {
        const { data: conv, error } = await sb.from("conversations")
          .upsert({ owner_id: uid, member_id: personId }, { onConflict: "owner_id,member_id" })
          .select("id").single();
        if (error || !conv) continue;  // can't create (no interest sub) — leave for next sync
        cid = conv.id; (S._convs || (S._convs = {}))[personId] = cid;
      }
      const newMsgs = mine.slice(sent).map(x => ({ conversation_id: cid, sender_id: uid, body: x.x }));
      const { error } = await sb.from("messages").insert(newMsgs);
      if (!error) synced.msgs[personId] = mine.length;
    }
  }

  /* ---------- realtime chat (falls back to polling) ---------- */
  function incomingMsg(S, personId, m, render) {
    const list = S.chats[personId] || (S.chats[personId] = []);
    list.push({ f: "them", x: m.body, t: m.created_at ? new Date(m.created_at).getTime() : Date.now() });
    if ((location.hash || "") === `#chat-${personId}`) {
      render(); document.getElementById("composer")?.focus();
    } else if (typeof toast === "function") {
      const p = typeof person === "function" ? person(personId) : null;
      toast(`New message from ${p ? p.name : "someone"}`);
    }
  }

  function startRealtime(S, render) {
    if (!enabled || !user) return;
    sb.channel("vm-messages")
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "messages" }, (payload) => {
        const m = payload.new;
        if (m.sender_id === user.id) return;  // mine is already local
        const convs = S._convs || (S._convs = {});
        const personId = Object.keys(convs).find(k => convs[k] === m.conversation_id);
        if (personId) return incomingMsg(S, personId, m, render);
        // brand-new conversation (someone just accepted us) — resolve lazily
        sb.from("conversations").select("*").eq("id", m.conversation_id).maybeSingle()
          .then(({ data: c }) => {
            if (!c) return;
            const other = c.owner_id === user.id ? c.member_id : c.owner_id;
            convs[other] = c.id;
            incomingMsg(S, other, m, render);
          });
      })
      // someone just subscribed to you (support or interest)
      .on("postgres_changes", { event: "INSERT", schema: "public", table: "subscriptions",
        filter: `owner_id=eq.${user.id}` }, async (payload) => {
        const s = payload.new;
        if (!S.people.find(p => p.id === s.subscriber_id)) {
          const { data: p } = await sb.from("profiles").select("*").eq("id", s.subscriber_id).maybeSingle();
          if (p) {
            const [pp, pt, ph] = await Promise.all([
              sb.from("pins").select("*").eq("owner_id", s.subscriber_id),
              sb.from("timeline_entries").select("*").eq("owner_id", s.subscriber_id),
              sb.from("photos").select("*").eq("owner_id", s.subscriber_id).eq("status", "approved"),
            ]);
            S.people.push(profileToPerson(p, pp.data, pt.data, await photosToSpecs(ph.data), 0, 0));
          }
        }
        S.subscribers.unshift({ id: s.subscriber_id, type: s.type, note: s.note || "", when: "just now" });
        const name = (S.people.find(p => p.id === s.subscriber_id) || {}).name || "Someone";
        if (typeof toast === "function") toast(s.type === "interest" ? `${name} is interested in you` : `${name} supports your vision`);
        render();
      })
      .subscribe(status => {
        if (status === "CHANNEL_ERROR" || status === "TIMED_OUT") startMsgPoll(S, render);
      });
  }

  /* ---------- chat poll (fallback when realtime is unavailable) ---------- */
  function startMsgPoll(S, render) {
    if (!enabled || msgPoller) return;
    msgPoller = setInterval(async () => {
      if (!user || !(location.hash || "").startsWith("#chat-")) return;
      const personId = location.hash.slice(6);
      const cid = (S._convs || {})[personId];
      if (!cid) return;
      const { data: msgs } = await sb.from("messages").select("*")
        .eq("conversation_id", cid).order("created_at");
      if (!msgs) return;
      const list = msgs.map(m => ({ f: m.sender_id === user.id ? "me" : "them", x: m.body, t: new Date(m.created_at).getTime() }));
      const cur = S.chats[personId] || [];
      if (list.length !== cur.length) {
        S.chats[personId] = list;
        synced.msgs[personId] = list.filter(m => m.f === "me").length;
        render();
        document.getElementById("composer")?.focus();
      }
    }, 4000);
  }

  /* ---------- password recovery (self-service + admin-triggered) ---------- */
  async function resetPassword(email) {
    const { error } = await sb.auth.resetPasswordForEmail(email, { redirectTo: location.origin + location.pathname });
    return error ? error.message : null;
  }

  /* ---------- admin console (staff only — RLS + guard triggers enforce) ---------- */
  async function adminAudit(targetId, action, meta) {
    await sb.from("admin_actions").insert({ actor_id: user.id, target_id: targetId || null, action, meta: meta || {} });
  }

  async function loadAdmin() {
    if (!user) return null;
    const [usersRes, reportsRes, photosRes, logRes, msgsCount, convsCount] = await Promise.all([
      sb.from("profiles").select("id,name,age,city,role,banned,suspended_until,ban_reason,created_at").order("created_at", { ascending: false }),
      sb.from("reports").select("*").order("created_at", { ascending: false }),
      sb.from("photos").select("*").eq("status", "pending").order("created_at"),
      sb.from("admin_actions").select("*").order("created_at", { ascending: false }).limit(30),
      sb.from("messages").select("id", { count: "exact", head: true }),
      sb.from("conversations").select("id", { count: "exact", head: true }),
    ]);
    const users = usersRes.data || [];
    const nameOf = id => (users.find(u => u.id === id) || {}).name || "Unknown";
    const reports = (reportsRes.data || []).map(r => ({
      ...r, reporter: nameOf(r.reporter_id), reported: nameOf(r.reported_id),
      when: new Date(r.created_at).toLocaleDateString(),
    }));
    const photos = (await Promise.all((photosRes.data || []).map(async p => ({
      ...p, owner: nameOf(p.owner_id), spec: await resolvePhoto(p),
    })))).filter(p => p.spec);
    const now = Date.now();
    return {
      users: users.map(u => ({
        ...u,
        status: u.banned ? "banned" : (u.suspended_until && new Date(u.suspended_until).getTime() > now ? "suspended" : "active"),
        when: new Date(u.created_at).toLocaleDateString(),
      })),
      reports,
      openReports: reports.filter(r => r.status === "open"),
      photos,
      log: (logRes.data || []).map(a => ({ ...a, actor: nameOf(a.actor_id), target: nameOf(a.target_id), when: new Date(a.created_at).toLocaleString() })),
      stats: {
        users: users.length,
        active: users.filter(u => !u.banned && !(u.suspended_until && new Date(u.suspended_until).getTime() > now)).length,
        banned: users.filter(u => u.banned).length,
        suspended: users.filter(u => !u.banned && u.suspended_until && new Date(u.suspended_until).getTime() > now).length,
        staff: users.filter(u => u.role !== "user").length,
        newWeek: users.filter(u => now - new Date(u.created_at).getTime() < 7 * 864e5).length,
        openReports: reports.filter(r => r.status === "open").length,
        pendingPhotos: photos.length,
        conversations: convsCount.count || 0,
        messages: msgsCount.count || 0,
      },
    };
  }

  async function adminSetRole(targetId, role) {
    const { error } = await sb.from("profiles").update({ role }).eq("id", targetId);
    if (!error) await adminAudit(targetId, "role", { role });
    return error ? error.message : null;
  }
  async function adminSetStatus(targetId, fields) {
    const { error } = await sb.from("profiles").update(fields).eq("id", targetId);
    if (!error) await adminAudit(targetId, fields.banned ? "ban" : fields.suspended_until ? "suspend" : "unban", fields);
    return error ? error.message : null;
  }
  async function adminResolveReport(id, status) {
    const { error } = await sb.from("reports").update({ status, resolved_by: user.id, resolved_at: new Date().toISOString() }).eq("id", id);
    if (!error) await adminAudit(null, "report_" + status, { report: id });
    return error ? error.message : null;
  }
  async function adminPhoto(id, status, ownerId) {
    const { error } = await sb.from("photos").update({ status }).eq("id", id);
    if (!error) await adminAudit(ownerId, "photo_" + status, { photo: id });
    return error ? error.message : null;
  }

  return { enabled, boot, needsAuth, sendCode, verifyCode, signInPassword, signInOAuth, signOut, loadInto, push, syncNow, uploadPhoto, startRealtime, startMsgPoll, resetPassword,
    loadAdmin, adminSetRole, adminSetStatus, adminResolveReport, adminPhoto,
    get user() { return user; } };
})();
