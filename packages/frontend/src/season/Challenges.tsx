import { useState } from "preact/hooks";
import {
	Award, Flag, Plus,
} from "lucide-preact";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { Card } from "../components/Card/Card";
import { Field } from "../club/shared";
import {
	type Activity, practices,
} from "../club/activities";
import {
	type Challenge, type Club, contribution,
} from "./model";
import {
	Practice, Bar,
} from "./Fields";

function Objective({
	item, send, busy,
}: Club & { item: Challenge }) {
	const [adding, show] = useState(false);
	const [label, set] = useState("");
	const preview = contribution(item, label);
	return (
		<Card className="hb-stack">
			<div className="hb-between">
				<span className="hb-chip">{ practices[item.activity] }</span>
				{ item.badge &&
					<span className="hb-row text-teal font-semibold">
						<Award size={18} />
						Badge obtenu
					</span> }
			</div>
			<div className="hb-list">
				<h3>{ item.title }</h3>
				<div className="hb-between">
					<strong className="sport-metric">
						{ item.progress } sur { item.target }
					</strong>
					<small>
						{ item.progress >= item.target ? "Objectif atteint" : `Encore ${item.target - item.progress} découverte${item.target - item.progress > 1 ? "s" : ""}` }
					</small>
				</div>
				<Bar done={item.progress} target={item.target} label="Progression du club" />
			</div>
			{ !!item.items.length &&
				<details className="hb-item">
					<summary>Découvertes du club · { item.items.length }</summary>
					<p>{ item.items.join(" · ") }</p>
				</details> }
			{ !!item.mine.length && <small>Mes contributions · { item.mine.join(" · ") }</small> }
			{ adding ?
				<form
					className="hb-list"
					onSubmit={async (e) => {
						e.preventDefault();
						if (!label.trim() || preview.mine) {
							return;
						}
						if (
							await send({
								action: "contribute",
								id: item.id,
								label: label.trim(),
							})
						) {
							show(false);
							set("");
							toast.success("Contribution enregistrée.");
						}
					}}
				>
					<Field name="Nom du lieu ou de la liaison">
						<input value={label} required maxLength={100} onInput={e => set(e.currentTarget.value)} />
					</Field>
					<p>
						Seul le nom saisi sera visible dans ce défi. Votre position, votre vitesse et votre itinéraire restent privés.
					</p>
					{ label.trim() &&
						<div className="hb-item" role="status">
							<strong>
								Total prévu · { preview.projected } sur { item.target }
							</strong>
							{ preview.mine ?
								<p>Vous avez déjà contribué pour ce lieu.</p> :
								preview.duplicate && <p>Lieu déjà découvert. Votre contribution sera reconnue sans augmenter le total.</p> }
						</div> }
					<div className="hb-row">
						<Button type="submit" disabled={busy || !label.trim() || preview.mine}>
							Valider ma contribution
						</Button>
						<Button type="button" tone="secondary" onClick={() => show(false)}>
							Annuler
						</Button>
					</div>
				</form> :
				<Button className="justify-self-start" onClick={() => show(true)}>
					Proposer ma contribution
				</Button> }
		</Card>
	);
}
export function Challenges(props: Club) {
	const {
		board, send, busy,
	} = props;
	const [creating, create] = useState(false);
	const [activity, choose] = useState<Activity>("gravel");
	return (
		<>
			<div className="hb-between">
				<h2 className="hb-row">
					<Flag className="text-teal" size={19} />
					Défis coopératifs
				</h2>
				{ board.admin && !creating &&
					<Button tone="secondary" onClick={() => create(true)}>
						<Plus size={16} />
						Créer un défi
					</Button> }
			</div>
			{ board.admin && creating &&
				<Card>
					<form
						className="hb-stack"
						onSubmit={async (e) => {
							e.preventDefault();
							const f = new FormData(e.currentTarget);
							if (
								await send({
									action: "challenge",
									title: String(f.get("title")).trim(),
									activity,
									target: Number(f.get("target")),
								})
							) {
								create(false);
							}
						}}
					>
						<div className="hb-grid">
							<Field name="Objectif commun">
								<input name="title" maxLength={100} required placeholder="Les cols du massif" />
							</Field>
							<Practice activity={activity} change={choose} all />
							<Field name="Nombre de lieux ou de liaisons">
								<input type="number" min={1} max={500} required name="target" defaultValue={20} />
							</Field>
						</div>
						<div className="hb-row">
							<Button type="submit" disabled={busy}>
								Publier le défi
							</Button>
							<Button type="button" tone="secondary" onClick={() => create(false)}>
								Annuler
							</Button>
						</div>
					</form>
				</Card> }
			<small>Chaque lieu compte une fois pour le groupe. Tous les membres qui le proposent peuvent être reconnus.</small>
			{ !board.challenges.length && <Card>Aucun défi en cours dans le club.</Card> }
			<div className="sport-split">
				{ board.challenges.map(item =>
					<Objective key={item.id} {...props} item={item} />) }
			</div>
		</>
	);
}
