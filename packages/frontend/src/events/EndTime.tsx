import { Clock3 } from "lucide-preact";
import { toast } from "react-toastify";
import { dateLabel } from "../club/shared";
import { Button } from "../components/Button/Button";
import { EEventStatus } from "../types/EEventStatus";
import type { BoardProps } from "./board";
import { useEventDecision } from "./EventDecision";
import { remainingMinutes } from "./eventValues";

export function EndTime({
	me, data, busy, current, send,
}: BoardProps & { current: boolean }) {
	const {
		finish, originalFinish, sharingUntil, group,
	} = data;
	const {
		ask, dialog,
	} = useEventDecision();
	const remaining = remainingMinutes(finish, originalFinish);
	const canExtend = me.organizer && group.phase === EEventStatus.Now && group.now < finish;
	async function extend(minutes: 30 | 60) {
		if (!canExtend || minutes > remaining || !current) { return; }
		const next = dateLabel(finish + minutes * 60000);
		if (await ask({
			title: `Prolonger de ${minutes} minutes ?`,
			action: "Confirmer la prolongation",
			description:
				<>
					<p>Fin actuelle · { dateLabel(finish) }</p>
					<strong>Nouvelle fin · { next }</strong>
					<p>Les inscrits seront prévenus. Chacun gardera son échéance de partage GPS, sauf nouvel accord dans l’application Android.</p>
				</>,
		}) && await send({
			action: "extend",
			minutes,
			expectedFinish: finish,
		})) { toast.success(`Sortie prolongée jusqu’au ${next}`); }
	}
	return (
		<>
			{ dialog }
			<div className="hb-item">
				<div className="hb-row">
					<Clock3 size={18} className="text-teal"/>
					<strong>Fin prévue · { dateLabel(finish) }</strong>
				</div>
				{ finish > originalFinish && <small>Fin initiale · { dateLabel(originalFinish) }</small> }
				<p>Échéance de mon partage GPS · { dateLabel(sharingUntil) }</p>
				<small>Si vous partagez votre position, seule l’application Android permet de prolonger ce partage avec votre accord.</small>
			</div>
			{ canExtend && (remaining >= 30 ?
				<>
					<p>Prolongation encore disponible · { remaining } min sur 180 min</p>
					<div className="hb-row">
						{ ([30, 60] as const).map(minutes => minutes <= remaining &&
							<Button key={minutes} disabled={!current || busy} onClick={() => extend(minutes)}>
								Ajouter { minutes } min
							</Button>) }
					</div>
				</> :
				<p>La limite de trois heures de prolongation est atteinte.</p>) }
		</>
	);
}
