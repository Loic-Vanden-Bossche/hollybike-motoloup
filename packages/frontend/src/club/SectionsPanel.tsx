import {
	useEffect, useState,
} from "preact/hooks";
import {
	Bike, Plus, UsersRound,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { useEventDecision } from "../events/EventDecision";
import { EUserStatus } from "../types/EUserStatus";
import type { TList } from "../types/TList";
import type { TUser } from "../types/TUser";
import { useApi } from "../utils/useApi";
import {
	Activity, activities, practices, Section, Sections,
} from "./activities";
import {
	Field, Feedback, useAction,
} from "./shared";
import { useSections } from "./PracticePicker";

type Form = Omit<Section, "id" | "subscribed"> & { id?: number };
const empty: Form = {
	name: "",
	activities: [],
	leaders: [],
	equipment: "",
	vocabulary: "",
};

export function SectionsPanel({
	club, preferences = false,
}: {
	club: number;
	preferences?: boolean;
}) {
	const [tick, reload] = useState(0);
	const [draft, edit] = useState<Form>();
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		busy, run,
	} = useAction();
	const {
		data, status,
	} = useSections(true, tick);
	const refresh = () => reload(n => n + 1);
	if (!data) { return <Card className="lg:col-span-2"><Feedback status={status} retry={refresh}/></Card>; }
	const { sections } = data;
	const manage = !preferences && data.canManage;
	if (!manage && !sections.length) { return null; }
	const save = (body: object) => run<Sections>("/sections", body, () => {
		edit(undefined);
		refresh();
		toast.success(preferences ? "Alertes mises à jour" : "Sections mises à jour");
	}, "PATCH");
	return (
		<Card className="hb-stack lg:col-span-2">
			{ dialog }
			<div className="hb-between">
				<div className="hb-list">
					<span className="ride-kicker">Pratiques</span>
					<h2>{ preferences ? "Mes alertes par section" : "Sections du club" }</h2>
				</div>
				{ manage && !draft &&
					<Button disabled={busy || sections.length >= 64} onClick={() => edit(empty)}><Plus size={17}/>Créer une section</Button> }
			</div>
			{ preferences ?
				<p>Choisissez les annonces à recevoir. Votre filtre dans la liste des événements reste indépendant.</p> :
				<p>Regroupez les sorties par pratique. Chaque section peut avoir ses propres responsables et conseils de préparation.</p> }
			{ draft && manage ?
				<SectionForm club={club} draft={draft} busy={busy} close={() => edit(undefined)} save={save}/> :
				<div className="hb-grid">
					{ sections.map(s =>
						<section className="hb-item" key={s.id}>
							<h3>{ s.name }</h3>
							<div className="hb-row">
								{ s.activities.map(a => <span key={a} className="hb-chip">{ a !== "moto" && <Bike aria-hidden="true"/> }{ practices[a] }</span>) }
							</div>
							{ s.equipment && <p>Matériel conseillé · { s.equipment }</p> }
							{ s.vocabulary && <p>Vocabulaire · { s.vocabulary }</p> }
							{ manage &&
								<>
									<small className="hb-row"><UsersRound size={16}/>{ s.leaders.length } responsable{ s.leaders.length > 1 && "s" }</small>
									<div className="hb-row">
										<Button tone="secondary" disabled={busy} onClick={() => edit(s)}>Modifier</Button>
										<Button
											tone="danger" disabled={busy} onClick={async () => {
												if (await ask({
													title: "Supprimer cette section ?",
													description: s.name,
													danger: true,
													action: "Supprimer",
												})) {
													void save({
														action: "delete",
														id: s.id,
													});
												}
											}}
										>Supprimer
										</Button>
									</div>
								</> }
							{ preferences &&
								<label className="min-h-11 flex items-center">
									<input
										type="checkbox" checked={s.subscribed} disabled={busy} onChange={e => save({
											action: "subscribe",
											id: s.id,
											value: e.currentTarget.checked,
										})}
									/>Recevoir les annonces de { s.name }
								</label> }
						</section>) }
				</div> }
		</Card>
	);
}

function SectionForm({
	club, draft, busy, save, close,
}: {
	club: number;
	draft: Form;
	busy: boolean;
	save: (body: object) => void;
	close: () => void;
}) {
	const [selected, select] = useState<Activity[]>(draft.activities);
	const [leaders, assign] = useState(draft.leaders);
	const [query, search] = useState("");
	const [filter, setFilter] = useState("");
	const [known, store] = useState<Record<number, string>>({});
	const [page, changePage] = useState(0);
	const [tick, refresh] = useState(0);
	useEffect(() => {
		const t = setTimeout(() => {
			changePage(0);
			setFilter(query.trim());
		}, 250);
		return () => clearTimeout(t);
	}, [query]);
	const {
		data, status,
	} = useApi<TList<TUser>>(`/users?id_association=eq:${club}&query=${encodeURIComponent(filter)}&page=${page}&per_page=10`, [tick]);
	useEffect(() => {
		if (data) {
			store(previous => ({
				...previous,
				...Object.fromEntries(data.data.map(u => [u.id, u.username])),
			}));
		}
	}, [data]);
	return (
		<form
			onSubmit={(e) => {
				e.preventDefault();
				const values = new FormData(e.currentTarget);
				const read = (key: string) => String(values.get(key) ?? "").trim();
				if (!read("name")) { return toast.warn("Indiquez le nom de la section."); }
				save({
					action: "save",
					id: draft.id,
					name: read("name"),
					activities: selected,
					leaders,
					vocabulary: read("vocabulary"),
					equipment: read("equipment"),
				});
			}}
		>
			<fieldset disabled={busy} className="hb-stack">
				<div className="hb-split">
					<div className="hb-stack">
						<Field name="Nom de la section"><input name="name" required maxLength={60} defaultValue={draft.name}/></Field>
						<fieldset>
							<legend className="font-semibold">Pratiques de la section</legend>
							{ activities.map(a =>
								<label key={a} className="flex items-center min-h-11">
									<input
										type="checkbox" checked={selected.includes(a)} onChange={e =>
											select(e.currentTarget.checked ? [...selected, a] : selected.filter(v => v !== a))}
									/>
									{ practices[a] }
								</label>) }
						</fieldset>
					</div>
					<div className="hb-stack">
						<Field name="Matériel conseillé"><textarea name="equipment" maxLength={300} rows={2} defaultValue={draft.equipment}/></Field>
						<Field name="Vocabulaire"><input name="vocabulary" maxLength={100} defaultValue={draft.vocabulary}/></Field>
						<Field name="Responsables"><input type="search" value={query} onInput={e => search(e.currentTarget.value)} placeholder="Rechercher un membre…"/></Field>
						<div className="hb-row">
							{ leaders.map(id =>
								<button type="button" key={id} className="hb-chip min-h-11" onClick={() => assign(leaders.filter(l => l !== id))}>
									Retirer { known[id] ?? `le membre n° ${id}` } ×
								</button>) }
						</div>
						{ !data ? <Feedback status={status} retry={() => refresh(n => n + 1)}/> :
							<div className="hb-row">
								{ data.data.filter(u => u.association.id === club && u.status === EUserStatus.Enabled && !leaders.includes(u.id)).map(u =>
									<button key={u.id} type="button" className="ui-trigger min-h-11 px-3" disabled={leaders.length >= 24} onClick={() => assign([...leaders, u.id])}>
										+ { u.username }
									</button>) }
								{ !data.total_data && <small>Aucun membre trouvé.</small> }
								{ page > 0 && <Button type="button" tone="secondary" onClick={() => changePage(page - 1)}>Précédent</Button> }
								{ page + 1 < data.total_page && <Button type="button" tone="secondary" onClick={() => changePage(page + 1)}>Suivant</Button> }
							</div> }
					</div>
				</div>
				<div className="hb-row">
					<Button type="submit" disabled={!selected.length} loading={busy}>Enregistrer la section</Button>
					<Button type="button" tone="secondary" onClick={close}>Annuler</Button>
				</div>
			</fieldset>
		</form>
	);
}
