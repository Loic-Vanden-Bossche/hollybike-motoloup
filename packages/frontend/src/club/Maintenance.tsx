import { Link } from "react-router-dom";
import { useState } from "preact/hooks";
import { toast } from "react-toastify";
import { Card } from "../components/Card/Card";
import { Button } from "../components/Button/Button";
import {
	api, useApi,
} from "../utils/useApi";
import { useEventDecision } from "../events/EventDecision";
import {
	cents, euros, localMinute,
} from "../events/eventValues";
import {
	base64, download, Feedback, Field, dateLabel, problem, useAction,
} from "./shared";
type Service = {
	kind: string;
	done: boolean;
	date?: Date;
	km?: number;
	note?: string;
	cents?: number
};
type Row = {
	id: number;
	entry: Service;
	invoice?: string
};
type Book = {
	owner: number;
	book: {
		name: string;
		revision: number;
		reading?: number;
		measured?: number;
		meters: number;
		rows: Row[]
	};
};
const kinds: Record<string, string> = {
	service: "Révision",
	oil: "Vidange",
	tires: "Pneus",
	chain: "Transmission",
	brakes: "Freins",
	inspection: "Contrôle technique",
	insurance: "Assurance",
};
const iso = (date?: Date) => date?.toISOString().slice(0, 10) ?? "";
export function Maintenance({
	bike, onChange,
}: {
	bike: number;
	onChange: () => void;
}) {
	const url = `/rider/maintenance/${ bike}`;
	const [tick, refresh] = useState(0);
	const {
		data, status,
	} = useApi<Book>(url, [tick]);
	const {
		ask, dialog,
	} = useEventDecision();
	const {
		run, busy,
	} = useAction();
	const [editing, select] = useState<number>();
	const [done, setDone] = useState(false);
	const [reading, wait] = useState(false);
	const retry = () => {
		select(undefined);
		refresh(n => n + 1);
	};
	if (!data?.book) {
		return <Feedback status={status} retry={retry} />;
	}
	const {
		rows, revision, reading: km, meters,
	} = data.book;
	const estimated = km == null ? undefined : km + Math.floor(meters / 1000);
	const entry = rows.find(row => row.id === editing);
	function save(change: object) {
		run<Book>(url, {
			revision,
			...change,
		}, () => {
			toast.success("Entretien mis à jour");
			onChange();
			retry();
		});
	}
	async function invoice(id: number) {
		const result = await api<{
			type: string;
			data: string
		}>(`${url }/invoice/${ id}`);
		if (!result.data) {
			toast.error(problem(result.status));
			return;
		}
		const file = result.data;
		download(
			new Blob([Uint8Array.from(atob(file.data), ch => ch.charCodeAt(0))], { type: file.type === "pdf" ? "application/pdf" : "image/jpeg" }),
			`entretien-${ id }.${ file.type}`,
		);
	}
	const today = localMinute(new Date()).slice(0, 10);
	return (
		<Card className="hb-stack hb-enter">
			{ dialog }
			<div className="hb-between">
				<h2>Carnet d’entretien · { data.book.name }</h2>
				<Link className="ui-trigger px-4 py-3" to={`/saison?vue=composants&moto=${bike}`}>Composants</Link>
				<Button tone="secondary" onClick={retry}>
					Actualiser
				</Button>
			</div>
			<div className="hb-row">
				<span className="hb-chip">
					{ estimated == null ? "Compteur à renseigner" : `${estimated.toLocaleString("fr-FR") } km estimés` }
				</span>
				<strong>{ euros(rows.reduce((n, r) => n + (r.entry.cents ?? 0), 0)) } d’entretien</strong>
			</div>
			<form
				key={revision}
				className="hb-row"
				onSubmit={(e) => {
					e.preventDefault();
					save({
						action: "counter",
						reading: Number(new FormData(e.currentTarget).get("km")),
					});
				}}
			>
				<Field name="Compteur réel (km)">
					<input name="km" type="number" min={0} max={9999999} defaultValue={km} required />
				</Field>
				<Button type="submit" tone="secondary" disabled={busy}>
					Actualiser le compteur
				</Button>
				{ data.book.measured && <small>Dernier relevé le { dateLabel(data.book.measured, false) }</small> }
			</form>
			{ editing != null ?
				<form
					key={editing}
					className="hb-item"
					onSubmit={async (e) => {
						e.preventDefault();
						const f = new FormData(e.currentTarget);
						const text = (key: string) => String(f.get(key) ?? "").trim();
						const cost = cents(text("cost"));
						if (!text("date") && !text("km") || text("cost") && cost == null) {
							return toast.error("Vérifiez la date, le kilométrage et le coût.");
						}
						const next = text("next") || text("nextKm");
						const file = f.get("file");
						let attachment: string | undefined = f.has("clear") ? "" : undefined;
						if (file instanceof File && file.size) {
							if (file.size > 4194304 || !["image/jpeg", "application/pdf"].includes(file.type)) {
								return toast.error("PDF ou JPEG de 4 Mo maximum.");
							}
							wait(true);
							try {
								attachment = await base64(file);
							} catch {
								return toast.error("Lecture du document impossible.");
							} finally {
								wait(false);
							}
						}
						save({
							action: "save",
							id: entry?.id,
							invoice: done ? attachment : "",
							entry: {
								kind: text("kind"),
								done,
								date: text("date") || undefined,
								km: text("km") ? +text("km") : undefined,
								note: text("note"),
								cents: cost,
							},
							next: next ?
								{
									kind: text("kind"),
									done: false,
									date: text("next") || undefined,
									km: text("nextKm") ? +text("nextKm") : undefined,
								} :
								undefined,
						});
					}}
				>
					<label>
						<input type="checkbox" checked={done} onChange={() => setDone(!done)} disabled={!!entry?.entry.done} />
						Intervention effectuée
					</label>
					<div className="hb-grid">
						<Field name="Opération">
							<select name="kind" defaultValue={entry?.entry.kind}>
								{ Object.entries(kinds).map(([v, n]) =>
									<option key={v} value={v}>
										{ n }
									</option>) }
							</select>
						</Field>
						<Field name="Date">
							<input
								type="date"
								name="date"
								required={done}
								max={done ? today : undefined}
								defaultValue={iso(entry?.entry.date)}
							/>
						</Field>
						<Field name="Kilométrage">
							<input type="number" min={0} max={9999999} name="km" defaultValue={entry?.entry.km} />
						</Field>
						{ done &&
							<>
								<Field name="Coût (€)">
									<input
										inputMode="decimal"
										name="cost"
										defaultValue={entry?.entry.cents != null ? entry.entry.cents / 100 : ""}
									/>
								</Field>
								<Field name="Facture PDF ou JPEG">
									<input type="file" accept="image/jpeg,application/pdf" name="file" />
								</Field>
								{ entry?.invoice &&
									<label>
										<input type="checkbox" name="clear" />
										Retirer la facture
									</label> }
								<Field name="Prochaine date">
									<input type="date" name="next" />
								</Field>
								<Field name="Prochain kilométrage">
									<input type="number" min={0} max={9999999} name="nextKm" />
								</Field>
							</> }
					</div>
					<Field name="Note">
						<textarea name="note" maxLength={500} defaultValue={entry?.entry.note} />
					</Field>
					<div className="hb-row">
						<Button type="submit" loading={busy || reading}>
							Enregistrer
						</Button>
						<Button type="button" tone="secondary" onClick={() => select(undefined)}>
							Annuler
						</Button>
					</div>
				</form> :
				<div className="hb-row">
					{ [false, true].map(value =>
						<Button
							key={String(value)}
							tone={value ? "secondary" : "primary"}
							onClick={() => {
								select(0);
								setDone(value);
							}}
						>
							{ value ? "Ajouter une intervention" : "Planifier un entretien" }
						</Button>) }
				</div> }
			{ [false, true].map(history =>
				<section key={String(history)} className="hb-list">
					<h3>{ history ? "Historique" : "Échéances" }</h3>
					{ !rows.some(r => r.entry.done === history) && <small>Aucune opération.</small> }
					{ rows
						.filter(r => r.entry.done === history)
						.map(({
							id, entry: s, invoice: file,
						}) => {
							const due =
								!history &&
								(s.date && iso(s.date) <= today || estimated != null && s.km != null && estimated >= s.km);
							return (
								<div key={id} className="hb-item">
									<div className="hb-between">
										<strong>
											{ kinds[s.kind] } { due && <span className="text-red">· Échéance atteinte</span> }
										</strong>
										<span>
											{ [
												iso(s.date).split("-").reverse().join("/"),
												s.km != null ? `${s.km } km` : "",
												s.cents != null ? euros(s.cents) : "",
											]
												.filter(Boolean)
												.join(" · ") }
										</span>
									</div>
									{ s.note && <p>{ s.note }</p> }
									<div className="hb-row">
										{ file &&
											<Button tone="secondary" onClick={() => invoice(id)}>
												Télécharger la facture
											</Button> }
										<Button
											tone="secondary"
											onClick={() => {
												select(id);
												setDone(s.done);
											}}
										>
											Modifier
										</Button>
										<button
											className="text-red"
											disabled={busy}
											onClick={async () => {
												if (
													await ask({
														title: "Supprimer cette opération ?",
														action: "Supprimer",
														danger: true,
														description: "Le justificatif éventuel sera également supprimé.",
													})
												) {
													save({
														action: "delete",
														id,
													});
												}
											}}
										>
											Supprimer
										</button>
									</div>
								</div>
							);
						}) }
				</section>) }
		</Card>
	);
}
