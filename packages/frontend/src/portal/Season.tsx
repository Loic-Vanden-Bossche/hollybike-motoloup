import { useState } from "preact/hooks";
import {
	Download, Mail,
} from "lucide-preact";
import { toast } from "react-toastify";
import {
	dateLabel, download, Feedback, Field,
} from "../club/shared";
import { useEventDecision } from "../events/EventDecision";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { localMinute } from "../events/eventValues";
import { usePanel } from "./usePanel";
import {
	seasonCsv, recipients, SeasonView,
} from "./renewals";

export function Season({ office = false }: { office?: boolean }) {
	const year = new Date().getFullYear();
	const [current, select] = useState(year);
	return (
		<Card className="hb-stack w-full max-w-5xl mx-auto">
			<div className="hb-between">
				<h2>{ office ? "Adhésions saisonnières" : "Mon adhésion" }</h2>
				<Field name="Saison">
					<select value={current} onChange={e => select(Number(e.currentTarget.value))}>
						{ Array.from({ length: 101 }, (_, i) =>
							<option value={2000 + i} key={i}>
								{ 2000 + i }
							</option>) }
					</select>
				</Field>
			</div>
			<Roster key={current} year={current} office={office} />
		</Card>
	);
}

function Roster({
	year, office,
}: {
	year: number;
	office: boolean
}) {
	const {
		data, status, busy, refresh, send,
	} = usePanel<SeasonView>(`/club/season?year=${year}`);
	const [selected, select] = useState<number[]>([]);
	const [editing, edit] = useState<number>();
	const [preview, prepare] = useState(false);
	const {
		ask, dialog,
	} = useEventDecision();
	if (!data) {
		return <Feedback status={status} retry={refresh} />;
	}
	const {
		members, me, sections,
	} = data;
	const admin = office && data.admin;
	const renew = members.filter(m => m.renew);
	const targets = recipients(members, selected);
	return (
		<>
			{ dialog }
			{ admin &&
				<>
					<div className="hb-between">
						<span className="hb-chip">
							{ renew.length } à renouveler sur { members.length }
						</span>
						<Button
							tone="secondary"
							onClick={() =>
								download(new Blob([seasonCsv(data)], { type: "text/csv;charset=utf-8" }), `adhesions-${year}.csv`)}
						>
							<Download size={16} />
							Exporter en CSV
						</Button>
					</div>
					<small>Les adhésions absentes, échues ou à échéance dans les 30 jours sont à renouveler.</small>
					<div className="hb-row">
						<Button
							disabled={busy}
							tone="secondary"
							onClick={() => {
								select(selected.length ? [] : renew.map(m => m.member));
								prepare(false);
							}}
						>
							{ selected.length ? "Désélectionner" : "Sélectionner les renouvellements" }
						</Button>
						<Button disabled={busy || !selected.length} onClick={() => prepare(true)}>
							<Mail size={16} />
							Préparer les relances
						</Button>
					</div>
					{ preview &&
						<form
							className="hb-item"
							onSubmit={async (e) => {
								e.preventDefault();
								const message = String(new FormData(e.currentTarget).get("message")).trim();
								if (!message || !targets.length) {
									return;
								}
								if (
									await ask({
										title: "Envoyer les relances ?",
										description:
											<>
												<p>{ targets.map(t => t.name).join(", ") }</p>
												<p>{ message }</p>
											</>,
										action: "Envoyer",
									}) &&
									await send({
										action: "remind",
										members: targets.map(t => t.member),
										message,
									})
								) {
									prepare(false);
									select([]);
									toast.success("Relances envoyées");
								}
							}}
						>
							<strong>Destinataires · { targets.length }</strong>
							<p>{ targets.map(t => t.name).join(", ") }</p>
							<small>
								Exclus · { selected.length - targets.length } (à jour ou relances refusées). Une seule relance par membre,
								par saison et par jour.
							</small>
							<Field name="Message">
								<textarea
									name="message"
									required
									maxLength={500}
									defaultValue={`Pensez à renouveler votre adhésion pour la saison ${year} auprès du bureau.`}
								/>
							</Field>
							<div className="hb-row">
								<Button type="submit" loading={busy} disabled={!targets.length}>
									Vérifier et envoyer
								</Button>
								<Button type="button" tone="secondary" disabled={busy} onClick={() => prepare(false)}>
									Annuler
								</Button>
							</div>
						</form> }
				</> }
			{ members
				.filter(m => admin || m.member === me)
				.map(m =>
					<div key={m.member} className="hb-item">
						<div className="hb-between">
							{ admin ?
								<label className="min-h-11 flex items-center">
									<input
										type="checkbox"
										checked={selected.includes(m.member)}
										disabled={busy}
										onChange={(e) => {
											prepare(false);
											select(e.currentTarget.checked ? [...selected, m.member] : selected.filter(id => id !== m.member));
										}}
									/>
									{ m.name }
								</label> :
								<strong>{ m.name }</strong> }
							<span className={m.renew ? "text-yellow font-semibold" : "hb-chip"}>
								{ m.renew ? "À renouveler" : "À jour" }
							</span>
						</div>
						<p>{ m.until ? `Échéance le ${dateLabel(m.until, false)}` : "Aucune adhésion enregistrée" }</p>
						<p>
							{ sections
								.filter(s => m.sections.includes(s.id))
								.map(s => s.name)
								.join(" · ") || "Aucune section" }
						</p>
						{ !admin ?
							<label className="min-h-11 flex items-center">
								<input
									type="checkbox"
									checked={m.enabled}
									disabled={busy}
									onChange={e => send({
										action: "preference",
										enabled: e.currentTarget.checked,
									})}
								/>
								Recevoir les relances de renouvellement
							</label> :
							editing === m.member ?
								<form
									className="hb-list"
									onSubmit={async (e) => {
										e.preventDefault();
										const f = new FormData(e.currentTarget);
										const until = +new Date(`${f.get("until")}T23:59:59`);
										if (
											await send({
												action: "save",
												member: m.member,
												until,
												sections: f.getAll("section").map(Number),
											})
										) {
											edit(undefined);
											prepare(false);
											select([]);
											toast.success("Adhésion enregistrée");
										}
									}}
								>
									<Field name="Échéance">
										<input
											type="date"
											name="until"
											required
											defaultValue={m.until ? localMinute(new Date(m.until)).slice(0, 10) : `${year}-12-31`}
										/>
									</Field>
									{ sections.map(s =>
										<label key={s.id} className="min-h-11 flex items-center">
											<input type="checkbox" name="section" value={s.id} defaultChecked={m.sections.includes(s.id)} />
											{ s.name }
										</label>) }
									<div className="hb-row">
										<Button type="submit" loading={busy}>
											Enregistrer
										</Button>
										<Button type="button" disabled={busy} tone="secondary" onClick={() => edit(undefined)}>
											Annuler
										</Button>
									</div>
								</form> :
								<div className="hb-between">
									<small>{ m.enabled ? "Relances acceptées" : "Relances refusées" }</small>
									<Button tone="secondary" disabled={busy} onClick={() => edit(m.member)}>
										{ m.renew ? "Renouveler" : "Modifier" }
									</Button>
								</div> }
					</div>) }
			{ !admin && <small>Une adhésion échue n’efface ni votre compte ni votre carnet personnel.</small> }
		</>
	);
}
