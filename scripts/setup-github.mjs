// Crée les étiquettes, les phases, les tâches et le tableau de projet sur GitHub.
// Aperçu sans rien créer :  node scripts/setup-github.mjs --apercu
// Création réelle :         node scripts/setup-github.mjs
// On peut le relancer : ce qui existe déjà n'est pas créé en double.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";

const team = JSON.parse(readFileSync(new URL("./equipe.json", import.meta.url), "utf8"));
const { tasks, phases } = JSON.parse(readFileSync(new URL("./taches.json", import.meta.url), "utf8"));
const preview = process.argv.includes("--apercu");

if (preview) {
  for (const p of phases) {
    console.log(`\n${p.title} (jusqu'au ${p.end})`);
    for (const t of tasks.filter((x) => x.phase === p.title)) {
      console.log(`  [${t.role}] ${t.title} (${t.start} au ${t.end})`);
    }
  }
  console.log(`\n${tasks.length} tâches. Rien n'a été créé.`);
  process.exit(0);
}

if (JSON.stringify(team).match(/NOM_ORGANISATION|UTILISATEUR_GITHUB/)) {
  console.error("Remplis d'abord scripts/equipe.json avec les vrais noms GitHub.");
  process.exit(1);
}

const owner = team.proprietaire;
const repo = `${owner}/${team.depot}`;
const gh = (args, input) => execFileSync("gh", args, { encoding: "utf8", input, stdio: ["pipe", "pipe", "pipe"] }).trim();
const ghJson = (args) => JSON.parse(gh(args));

try {
  gh(["repo", "view", repo, "--json", "name"]);

  console.log("Étiquettes...");
  const labels = [["Données", "17694A"], ["Site", "2B4EE6"], ["Contenu", "C2257A"], ["Équipe", "F7BE16"]];
  for (const [name, color] of labels) gh(["label", "create", name, "--color", color, "--force", "-R", repo]);

  console.log("Phases...");
  const existing = ghJson(["api", `repos/${repo}/milestones?state=all&per_page=100`]).map((m) => m.title);
  for (const p of phases) {
    if (existing.includes(p.title)) continue;
    gh(["api", `repos/${repo}/milestones`, "-f", `title=${p.title}`, "-f", `due_on=${p.end}T17:00:00Z`]);
  }

  console.log("Tableau de projet...");
  const found = ghJson(["project", "list", "--owner", owner, "--limit", "100", "--format", "json"]).projects
    .find((p) => p.title === team.titreProjet);
  const project = found ?? ghJson(["project", "create", "--owner", owner, "--title", team.titreProjet, "--format", "json"]);
  const num = String(project.number);
  if (!found) gh(["project", "link", num, "--owner", owner, "--repo", team.depot]);

  const getFields = () => ghJson(["project", "field-list", num, "--owner", owner, "--limit", "50", "--format", "json"]).fields;
  let fields = getFields();
  const need = (name, extra) => {
    if (!fields.some((f) => f.name === name)) gh(["project", "field-create", num, "--owner", owner, "--name", name, ...extra]);
  };
  need("Rôle", ["--data-type", "SINGLE_SELECT", "--single-select-options", "Données,Site,Contenu,Équipe"]);
  need("Début", ["--data-type", "DATE"]);
  need("Fin", ["--data-type", "DATE"]);
  fields = getFields();
  const field = (name) => fields.find((f) => f.name === name);

  console.log("Tâches...");
  const issues = ghJson(["issue", "list", "-R", repo, "--state", "all", "--limit", "500", "--json", "title,url"]);
  const notAssigned = new Set();
  for (const t of tasks) {
    let url = issues.find((i) => i.title === t.title)?.url;
    if (!url) {
      const body = `## But\n\n${t.goal}\n\n## Terminé quand\n\n${t.done.map((d) => `- [ ] ${d}`).join("\n")}\n\n## Relu par\n\n${t.review}\n`;
      url = gh(["issue", "create", "-R", repo, "--title", t.title, "--body-file", "-", "--label", t.role, "--milestone", t.phase], body)
        .split("\n").pop();
      const people = t.role === "Équipe" ? Object.values(team.membres) : [team.membres[t.role]];
      for (const user of new Set(people)) {
        try { gh(["issue", "edit", url, "--add-assignee", user]); } catch { notAssigned.add(user); }
      }
    }
    const item = ghJson(["project", "item-add", num, "--owner", owner, "--url", url, "--format", "json"]);
    const set = (name, args) => gh(["project", "item-edit", "--id", item.id, "--project-id", project.id, "--field-id", field(name).id, ...args]);
    set("Rôle", ["--single-select-option-id", field("Rôle").options.find((o) => o.name === t.role).id]);
    set("Début", ["--date", t.start]);
    set("Fin", ["--date", t.end]);
    console.log(`  ${t.title}`);
  }

  console.log(`\nTerminé : ${tasks.length} tâches dans « ${team.titreProjet} ».`);
  if (project.url) console.log(project.url);
  if (notAssigned.size) {
    console.log(`\nÀ assigner à la main : ${[...notAssigned].join(", ")}.`);
    console.log("Vérifie le nom et que la personne a accepté l'invitation.");
  }
} catch (e) {
  console.error("\nArrêt :", (e.stderr || e.message).toString().trim());
  console.error("Vérifie que « gh » est installé, puis lance : gh auth login, et gh auth refresh -s project");
  console.error("Tu peux ensuite relancer ce script sans créer de doublons.");
  process.exit(1);
}
