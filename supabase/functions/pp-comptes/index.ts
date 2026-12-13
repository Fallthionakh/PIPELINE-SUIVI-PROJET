// Pipeline Suivi de Projet – gestion des comptes.
// Admin : crée les gestionnaires (et peut gérer tout le monde).
// Gestionnaire : crée ses membres et les rattache à ses projets.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const refus = (message: string) => json({ ok: false, error: message });

type Profil = { user_id: string; role: string; gestionnaire_id: string | null; actif: boolean; email: string; nom: string };

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ ok: false, error: "Méthode non autorisée." }, 405);
  try {
    const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
    const { data: who, error: whoErr } = await admin.auth.getUser(token);
    if (whoErr || !who?.user) return json({ ok: false, error: "Session expirée : reconnectez-vous." }, 401);
    const { data: me } = await admin.from("pp_profils").select("*").eq("user_id", who.user.id).maybeSingle<Profil>();
    if (!me || !me.actif) return json({ ok: false, error: "Votre compte n'a pas accès à la plateforme." }, 403);
    const b = await req.json().catch(() => ({}));
    const action = String(b.action || "");

    // Chacun peut corriger son propre nom et sa fonction
    if (action === "modifier" && String(b.user_id || "") === me.user_id) {
      const nom = String(b.nom || "").trim().slice(0, 120);
      if (!nom) return refus("Indiquez votre nom.");
      const { error } = await admin.from("pp_profils").update({ nom, fonction: String(b.fonction || "").trim().slice(0, 120) }).eq("user_id", me.user_id);
      if (error) return refus("Modification impossible : " + error.message);
      return json({ ok: true });
    }

    if (me.role !== "admin" && me.role !== "gestionnaire") return json({ ok: false, error: "Réservé aux gestionnaires de projet." }, 403);
    const estAdmin = me.role === "admin";

    // Vérifie que l'appelant peut gérer ce compte
    const cibleGerable = async (userId: string): Promise<Profil | null> => {
      const { data: c } = await admin.from("pp_profils").select("*").eq("user_id", userId).maybeSingle<Profil>();
      if (!c || c.user_id === me.user_id || c.role === "admin") return null;
      if (estAdmin) return c;
      return c.role === "membre" && c.gestionnaire_id === me.user_id ? c : null;
    };

    // Rattache un membre à des projets du même espace
    const rattacher = async (userId: string, espace: string, ids: unknown) => {
      const list = Array.isArray(ids) ? ids.map(String).filter(Boolean) : [];
      if (!list.length) return 0;
      const { data: projs } = await admin.from("pp_projets").select("id,gestionnaire_id").in("id", list);
      const ok = (projs || []).filter((p) => estAdmin || p.gestionnaire_id === espace);
      if (!ok.length) return 0;
      await admin.from("pp_membres").upsert(ok.map((p) => ({ projet_id: p.id, user_id: userId })), { onConflict: "projet_id,user_id" });
      return ok.length;
    };

    if (action === "creer") {
      const email = String(b.email || "").trim().toLowerCase();
      const nom = String(b.nom || "").trim().slice(0, 120);
      const fonction = String(b.fonction || "").trim().slice(0, 120);
      const password = String(b.password || "");
      const role = String(b.role || "membre");
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return refus("Adresse e-mail invalide.");
      if (!nom) return refus("Indiquez le nom de la personne.");
      if (role !== "gestionnaire" && role !== "membre") return refus("Rôle inconnu.");
      if (role === "gestionnaire" && !estAdmin) return refus("Seul l'administrateur peut créer un gestionnaire.");
      const espace = role === "membre" ? (estAdmin && b.gestionnaire_id ? String(b.gestionnaire_id) : me.user_id) : null;
      if (espace && espace !== me.user_id) {
        const { data: g } = await admin.from("pp_profils").select("role").eq("user_id", espace).maybeSingle();
        if (!g || (g.role !== "gestionnaire" && g.role !== "admin")) return refus("Gestionnaire introuvable.");
      }

      let userId = "";
      let existant = false;
      const { data: created, error: cErr } = await admin.auth.admin.createUser({
        email, password, email_confirm: true, user_metadata: { nom },
      });
      if (created?.user) {
        if (password.length < 8) { await admin.auth.admin.deleteUser(created.user.id); return refus("Mot de passe : 8 caractères au minimum."); }
        userId = created.user.id;
      } else {
        const msg = (cErr?.message || "") + " " + ((cErr as { code?: string })?.code || "");
        if (/password/i.test(msg) && !/already|exists/i.test(msg)) return refus("Mot de passe : 8 caractères au minimum.");
        if (!/already|exists/i.test(msg)) return refus("Création impossible : " + (cErr?.message || "erreur inconnue"));
        // L'adresse a déjà un compte (autre application du même projet) : on lui ouvre l'accès sans changer son mot de passe.
        let found: { id: string } | null = null;
        for (let page = 1; page <= 25 && !found; page++) {
          const { data: l, error: lErr } = await admin.auth.admin.listUsers({ page, perPage: 200 });
          if (lErr || !l?.users?.length) break;
          found = l.users.find((u) => (u.email || "").toLowerCase() === email) || null;
        }
        if (!found) return refus("Cette adresse est déjà utilisée.");
        const { data: deja } = await admin.from("pp_profils").select("user_id").eq("user_id", found.id).maybeSingle();
        if (deja) return refus("Cette personne a déjà un compte sur la plateforme.");
        userId = found.id;
        existant = true;
      }
      const { error: pErr } = await admin.from("pp_profils").insert({
        user_id: userId, email, nom, fonction, role, gestionnaire_id: espace, created_by: me.user_id,
      });
      if (pErr) {
        if (!existant) await admin.auth.admin.deleteUser(userId);
        return refus("Création impossible : " + pErr.message);
      }
      const n = espace ? await rattacher(userId, espace, b.projet_ids) : 0;
      return json({ ok: true, user_id: userId, existant, projets: n });
    }

    if (action === "motdepasse") {
      const c = await cibleGerable(String(b.user_id || ""));
      if (!c) return refus("Vous ne pouvez pas modifier ce compte.");
      const password = String(b.password || "");
      if (password.length < 8) return refus("Mot de passe : 8 caractères au minimum.");
      const { error } = await admin.auth.admin.updateUserById(c.user_id, { password });
      if (error) return refus("Modification impossible : " + error.message);
      return json({ ok: true });
    }

    if (action === "statut") {
      const c = await cibleGerable(String(b.user_id || ""));
      if (!c) return refus("Vous ne pouvez pas modifier ce compte.");
      const { error } = await admin.from("pp_profils").update({ actif: !!b.actif }).eq("user_id", c.user_id);
      if (error) return refus("Modification impossible : " + error.message);
      return json({ ok: true });
    }

    if (action === "modifier") {
      const c = await cibleGerable(String(b.user_id || ""));
      if (!c) return refus("Vous ne pouvez pas modifier ce compte.");
      const nom = String(b.nom || "").trim().slice(0, 120);
      if (!nom) return refus("Indiquez le nom de la personne.");
      const { error } = await admin.from("pp_profils").update({ nom, fonction: String(b.fonction || "").trim().slice(0, 120) }).eq("user_id", c.user_id);
      if (error) return refus("Modification impossible : " + error.message);
      return json({ ok: true });
    }

    return refus("Action inconnue.");
  } catch (e) {
    return json({ ok: false, error: "Erreur du serveur : " + ((e as Error)?.message || "inconnue") }, 500);
  }
});
