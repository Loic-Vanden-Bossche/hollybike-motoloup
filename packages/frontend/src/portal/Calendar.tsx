import { useState } from "preact/hooks";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { useEventDecision } from "../events/EventDecision";
import { backendBaseUrl } from "../config";
import { privateCalendar } from "./model";
import { usePanel } from "./usePanel";
import { CalendarSync } from "lucide-preact";
import {
	dateLabel, Feedback, Field,
} from "../club/shared";

type Calendar = {
	name: string;
	preview: {
		event: number;
		name: string;
		start: number;
		end?: number
	}[];
	subscriptions: {
		id: number;
		created: number
	}[];
	path?: string;
};
export function CalendarSettings() {
	const [open, show] = useState(false);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<h2 className="hb-row">
					<CalendarSync size={20} className="text-teal" />
					Agenda personnel
				</h2>
				<Button tone="secondary" onClick={() => show(!open)}>
					{ open ? "Fermer" : "Synchroniser mon agenda" }
				</Button>
			</div>
			{ open && <Subscriptions /> }
		</Card>
	);
}

function Subscriptions() {
	const {
		data, status, send, refresh, busy,
	} = usePanel<Calendar>("/club/calendar");
	const {
		ask, dialog,
	} = useEventDecision();
	if (!data) {
		return <Feedback status={status} retry={refresh} />;
	}
	const link = data.path && privateCalendar(data.path, new URL(backendBaseUrl, location.origin).href);
	return (
		<>
			{ dialog }
			<div className="hb-item">
				<strong>{ data.name }</strong>
				{ data.preview.slice(0, 3).map(e =>
					<span key={e.event}>
						{ dateLabel(e.start) } · { e.name }
					</span>) }
				{ !data.preview.length && <small>Votre prochain rendez-vous apparaîtra ici après inscription.</small> }
			</div>
			<p>
				L’abonnement synchronise les noms, dates et horaires de vos sorties, reports et annulations. Votre agenda peut
				mettre plusieurs heures à les actualiser. Gardez les alertes HollyBike pour les changements urgents.
			</p>
			<small>« Ajouter au calendrier » sur une sortie enregistre une copie ponctuelle.</small>
			{ link ?
				<div className="hb-item" data-active>
					<Field name="Lien privé · affiché une seule fois">
						<input readOnly value={link} onFocus={e => e.currentTarget.select()} />
					</Field>
					<small>
						Dans votre agenda, choisissez l’abonnement par URL et collez ce lien. Toute personne qui le possède peut lire
						ces rendez-vous.
					</small>
					<Button
						onClick={async () => {
							try {
								await navigator.clipboard.writeText(link);
								toast.success("Lien privé copié");
							} catch {
								toast.info("Sélectionnez le lien pour le copier.");
							}
						}}
					>
						Copier le lien privé
					</Button>
				</div> :
				<Button loading={busy} onClick={() => send({ action: "create" })}>
					S’abonner
				</Button> }
			{ !!data.subscriptions.length && <h3>Abonnements actifs</h3> }
			{ data.subscriptions.map(s =>
				<div key={s.id} className="hb-between">
					<span>Créé le { dateLabel(s.created) }</span>
					<Button
						disabled={busy}
						tone="danger"
						onClick={async () => {
							if (
								await ask({
									title: "Révoquer ce lien ?",
									description: "Les agendas connectés à ce lien ne recevront plus aucune donnée.",
									action: "Révoquer",
									danger: true,
								})
							) {
								await send({
									action: "revoke",
									id: s.id,
								});
							}
						}}
					>
						Révoquer
					</Button>
				</div>) }
		</>
	);
}
