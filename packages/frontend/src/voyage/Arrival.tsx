import {
	CheckCircle, Clock, MapPin,
} from "lucide-preact";
import { dateLabel } from "../club/shared";
import {
	clock, type AlertInfo,
} from "./model";

export function Arrival({
	info, now,
}: {
	info: AlertInfo;
	now: number
}) {
	const age = Math.max(0, Math.floor((now - info.updated) / 60000));
	return (
		<section className="hb-stack">
			<h2>{ info.title }</h2>
			<div className="hb-item" data-active>
				<h3 className="hb-row">
					{ info.arrived ? <CheckCircle size={20} /> : <Clock size={20} /> }
					{ info.arrived ? "Arrivée confirmée" : "Arrivée estimée" }
				</h3>
				<strong className="text-teal text-lg tabular-nums">
					{ clock(info.arrived ?? info.eta, info.offset, true) }
				</strong>
				<small>Heure locale à destination</small>
			</div>
			{ !info.arrived && info.lat != null && info.lon != null &&
				<p className="hb-row">
					<MapPin size={18} />
					Position communiquée · { info.lat.toFixed(5) }, { info.lon.toFixed(5) }
				</p> }
			<p>
				Dernière mise à jour · { dateLabel(info.updated) } ·{ " " }
				{ age < 1 ? "à l’instant" : age < 60 ? `il y a ${age} min` : `il y a ${Math.floor(age / 60)} h` }
			</p>
			{ !info.arrived &&
				<p>
					Une absence de nouvelles ne confirme pas l’arrivée. La position éventuelle correspond au dernier envoi.
				</p> }
			<small>
				Ces informations sont visibles par toute personne disposant du lien jusqu’au { dateLabel(info.expires) },
				sauf révocation anticipée.
			</small>
		</section>
	);
}
