/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Card } from "../components/Card/Card.tsx";
import {
	instant, localMinute,
} from "./eventValues.ts";
import { useUnsavedEvent } from "./useUnsavedEvent.ts";
import { Button } from "../components/Button/Button.tsx";
import {
	useEffect, useState,
} from "preact/hooks";
import {
	api, useApi,
} from "../utils/useApi.ts";
import { toast } from "react-toastify";
import { useNavigate } from "react-router-dom";
import { TEvent } from "../types/TEvent.ts";
import { useUser } from "../user/useUser.tsx";
import { EUserScope } from "../types/EUserScope.ts";
import { Select } from "../components/Select/Select.tsx";
import { TList } from "../types/TList.ts";
import { TAssociation } from "../types/TAssociation.ts";
import { RedStar } from "../components/RedStar/RedStar.tsx";

export function CreateEvent() {
	const navigate = useNavigate();
	const { user } = useUser();
	const [name, setName] = useState("");
	const [description, setDescription] = useState("");
	const [initialStart] = useState(() => localMinute(new Date(Date.now() + 3600000)));
	const [start, setStart] = useState(initialStart);
	const [end, setEnd] = useState("");
	const [busy, setBusy] = useState(false);
	const [association, setAssociation] = useState<number>();
	const {
		allowLeave, leaveDialog,
	} = useUnsavedEvent(!!(name || description || end || association || start !== initialStart));

	const [total, setTotal] = useState(20);

	const associations = useApi<TList<TAssociation>>(
		`/associations?per_page=${total}`,
		[],
		{ if: user?.scope === EUserScope.Root },
	);

	useEffect(() => {
		if (associations.data?.total_data !== undefined) {
			setTotal(associations.data?.total_data);
		}
	}, [associations.data?.total_data]);

	const departure = instant(start);
	const arrival = instant(end);
	const invalid = !departure || !!end && (!arrival || arrival <= departure);

	return (
		<div className={"ride-form"}>
			{ leaveDialog }
			<Card>
				<span className={"ride-kicker"}>Brouillon</span>
				<h2 className={"text-2xl font-bold mt-1"}>Préparer la sortie</h2>
				<p className={"text-sm text-subtext-1 mt-2 mb-6"}>Vous pourrez ajouter le trajet et le budget avant de publier la sortie.</p>
				<form onSubmit={e => e.preventDefault()}>
					<fieldset disabled={busy} className={"grid grid-cols-1 sm:grid-cols-2 items-center gap-4 min-w-0"}>
						<label className={"sm:col-span-2"}>Nom <span aria-hidden={"true"}><RedStar/></span>
							<input className={"ui-control p-3"} required maxLength={100} value={name} onInput={e => setName(e.currentTarget.value)} placeholder={"Nom"}/>
						</label>
						<label className={"sm:col-span-2"}>Description
							<textarea className={"ui-control p-3"} rows={3} maxLength={1000} placeholder={"Point de rendez-vous, équipement, rythme…"} value={description} onInput={e => setDescription(e.currentTarget.value)}/>
						</label>
						<label>Date de début <RedStar/>
							<input required className={"ui-control p-3"} type={"datetime-local"} value={start} onInput={e => setStart(e.currentTarget.value)}/>
						</label>
						<label>Date de fin
							<input className={"ui-control p-3"} aria-invalid={!!departure && invalid} type={"datetime-local"} value={end} onInput={e => setEnd(e.currentTarget.value)}/>
						</label>
						{ invalid && <p className={"sm:col-span-2 text-red text-sm"} role={"alert"}>{ departure ? "La fin doit être après le départ." : "Indiquez le départ." }</p> }
						{ user?.scope === EUserScope.Root &&
						<>
							<p className={"text-sm font-medium text-subtext-1"}>Association <RedStar/></p>
							<Select
								label={"Association"}
								value={association} onChange={value => setAssociation(value as number)}
								searchable={total > 5}
								options={associations.data?.data?.map(a => ({
									name: a.name,
									value: a.id,
								})) ?? []}
							/>
						</> }
						<Button
							type={"submit"}
							loading={busy} disabled={invalid || !name.trim() || user?.scope === EUserScope.Root && association === undefined}
							className={"sm:col-span-2 sm:justify-self-end"} onClick={() => {
								if (busy) { return; }
								if (!departure || invalid) { return; }
								setBusy(true);
								api<TEvent>("/events", {
									method: "POST",
									body: {
										name: name.trim(),
										description: description.trim() || undefined,
										start_date: departure.toISOString(),
										end_date: arrival?.toISOString(),
										association: user?.scope === EUserScope.Root ? association : undefined,
									},
								}).then((res) => {
									if (res.status === 201 && res.data !== undefined) {
										allowLeave();
										toast("Brouillon créé", { type: "success" });
										navigate(`/events/${res.data.id}`);
									} else if (res.status === 400) {
										toast(res.message, { type: "warning" });
									} else {
										toast(`Erreur: ${ res.message}`, { type: "error" });
									}
								}).finally(() => setBusy(false));
							}}
						>
							Créer
						</Button>
					</fieldset>
				</form>
			</Card>
		</div>
	);
}
