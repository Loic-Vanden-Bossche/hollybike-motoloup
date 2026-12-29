import { useState } from "preact/hooks";
import { v4 } from "uuid";
import {
	ArrowRight, Check, Clock3,
} from "lucide-preact";
import { toast } from "react-toastify";
import type {
	ExpenseStatement, Transfer,
} from "../types/TExpense";
import { Button } from "../components/Button/Button";
import {
	Field, problem, dateLabel,
} from "../club/shared";
import { useEventDecision } from "../events/EventDecision";
import {
	cents, euros, localMinute, instant,
} from "../events/eventValues";
import { api } from "../utils/useApi";

export function Payments({
	data, event, reload,
}: {
	data: ExpenseStatement;
	event: number;
	reload: () => void
}) {
	const {
		ask, dialog,
	} = useEventDecision();
	const [selected, select] = useState<Transfer>();
	const [busy, setBusy] = useState(false);
	const [key, newKey] = useState(() => v4());
	const outgoing = data.suggestions?.filter(t => t.from === data.me) ?? [];
	const list = data.payments ?? [];
	const name = (id: number) =>
		id === data.me ? "Moi" : data.members.find(m => m.id === id)?.name ?? "Ancien membre";
	const payment = outgoing.find(t => t.to === selected?.to && t.amount === selected.amount);
	if (!list.length && !outgoing.length) { return null; }
	async function save(body: object) {
		if (busy) { return; }
		setBusy(true);
		try {
			const result = await api<ExpenseStatement>(`/events/${event}/expenses/payments`, {
				method: "POST",
				body,
				parseDates: false,
			});
			if (result.data || result.status === 409) {
				select(undefined);
				newKey(v4());
				reload();
			}
			if (result.data) { toast.success("Suivi des règlements mis à jour."); } else { toast.error(problem(result.status)); }
		} finally {
			setBusy(false);
		}
	}
	return (
		<div className="hb-stack mb-4">
			{ dialog }
			<h3>Suivi des règlements</h3>
			<small>
				HollyBike n’exécute aucun virement. Le solde change uniquement lorsque le destinataire confirme la
				réception.
			</small>
			{ outgoing.map(t =>
				<div key={t.to} className="hb-between">
					<div>
						<strong>
							À envoyer à { name(t.to) } · { euros(t.amount) }
						</strong>
						<p>
							<small>Envois en attente déjà déduits</small>
						</p>
					</div>
					<Button
						disabled={busy}
						onClick={() => {
							newKey(v4());
							select(t);
						}}
					>
						Déclarer un envoi
					</Button>
				</div>) }
			{ payment &&
				<form
					key={payment.to}
					className="hb-item"
					onSubmit={(e) => {
						e.preventDefault();
						const fields = new FormData(e.currentTarget);
						const amount = cents(String(fields.get("amount")));
						const at = instant(String(fields.get("date")));
						if (!amount || amount > payment.amount || !at || +at > Date.now()) { return toast.warn("Vérifiez la date et le montant, dans la limite de la somme proposée."); }
						void save({
							action: "send",
							amount,
							to: payment.to,
							at: +at,
							requestId: key,
						});
					}}
				>
					<h3>Envoi à { name(payment.to) }</h3>
					<Field name="Montant envoyé (€)">
						<input name="amount" required inputMode="decimal" defaultValue={(payment.amount / 100).toFixed(2)} />
					</Field>
					<Field name="Date de l’envoi">
						<input
							name="date"
							type="datetime-local"
							required
							defaultValue={localMinute(new Date())}
							max={localMinute(new Date())}
						/>
					</Field>
					<div className="hb-row">
						<Button type="submit" loading={busy}>
							Enregistrer l’envoi
						</Button>
						<Button type="button" disabled={busy} tone="secondary" onClick={() => select(undefined)}>
							Annuler
						</Button>
					</div>
				</form> }
			{ list.map((p) => {
				const due = data.transfers.find(t => t.from === p.from && t.to === p.to);
				return (
					<div className="hb-item" key={p.id}>
						<div className="hb-between">
							<strong className="hb-row">
								{ name(p.from) }
								<ArrowRight size={14} />
								{ name(p.to) } · { euros(p.amount) }
							</strong>
							<span className="hb-chip">
								{ p.received ? <Check /> : <Clock3 /> }
								{ p.received ? "Reçu" : "Envoyé" }
								{ due && (p.received || p.amount < due.amount) ? " · Partiel" : "" }
							</span>
						</div>
						<small>
							Envoi du { dateLabel(p.at) }
							{ p.received && ` · Reçu le ${ dateLabel(p.received)}` }
						</small>
						{ !p.received && <p className="text-yellow">En attente de confirmation</p> }
						{ due && <p>Restant dû · { euros(due.amount) }</p> }
						{ !p.received && (p.from === data.me || p.to === data.me) &&
							<Button
								className="justify-self-start"
								tone="secondary"
								disabled={busy}
								onClick={async () => {
									const receive = p.to === data.me;
									if (
										await ask({
											title: receive ? "Avez-vous reçu ce règlement ?" : "Annuler cet envoi ?",
											action: receive ? "Confirmer la réception" : "Annuler l’envoi",
											description: `${name(p.from)} → ${name(p.to)} · ${euros(p.amount)}. ${receive ? "La confirmation est définitive." : "Cette action modifie seulement le suivi."}`,
											danger: !receive,
										})
									) {
										await save({
											action: receive ? "receive" : "cancel",
											id: p.id,
										});
									}
								}}
							>
								{ p.to === data.me ? "Confirmer la réception" : "Annuler l’envoi" }
							</Button> }
					</div>
				);
			}) }
		</div>
	);
}
