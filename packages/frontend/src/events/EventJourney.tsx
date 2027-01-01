import { FitDownload } from "../season/FitDownload";
import { activityOf } from "../club/activities";
import { PracticePicker } from "../club/PracticePicker";
import { EEventRole } from "../types/EEventRole";
import { EEventStatus } from "../types/EEventStatus";
import {
	Facts, StepEditor, DifficultyLink,
} from "./Difficulty";
import { Link } from "react-router-dom";
import {
	RouteActions, DownloadStages,
} from "../club/RouteActions";
import { useEventDecision } from "./EventDecision.tsx";
import { useState } from "preact/hooks";
import { previewMatrices } from "../theme/artwork";
import {
	Illustration, useImageSource,
} from "../theme/Picture";
import { MapPinOff } from "lucide-preact";
import { toast } from "react-toastify";
import { FileInput } from "../components/Input/FileInput.tsx";
import { Card } from "../components/Card/Card.tsx";
import { Button } from "../components/Button/Button.tsx";
import { ButtonDanger } from "../components/Button/ButtonDanger.tsx";
import {
	api, apiRaw, useApi,
} from "../utils/useApi.ts";
import { TEventDetail } from "../types/TEventDetail.ts";
import { TJourney } from "../types/TJourney.ts";
import { useTheme } from "../theme/context.tsx";
import { TJourneyPartial } from "../types/TJourneyPartial.ts";
import { TList } from "../types/TList.ts";

function JourneyThumbnail({ journey }: { journey: TJourneyPartial }) {
	const {
		dark, palette,
	} = useTheme();
	const night = journey.preview_image;
	const day = journey.preview_image_light;
	const image = useImageSource(dark ? night : day, dark ? day : night);
	const colors = palette.maps?.[dark ? "dark" : "light"];
	if (!image.src) {
		return night || day || colors ?
			<span className="club-art inline-flex items-center gap-2 rounded-xl py-2 px-3 text-sm">
				<MapPinOff aria-hidden size={18}/>Aperçu indisponible
			</span> : null;
	}
	return (
		<Illustration
			image={image}
			matrices={colors && previewMatrices(colors, image.src === night)}
			className="mx-auto w-full max-w-[26.67rem] aspect-[5/3] rounded-xl object-contain"
			lazy
			alt={`Carte du trajet ${journey.name}`}
		/>
	);
}

interface Props {
	openDepartures: () => void,
	detail: TEventDetail,
	editable: boolean,
	doReload: () => void
}

export function EventJourney({
	detail, editable, doReload, openDepartures,
}: Props) {
	const {
		event, journey_steps: steps,
	} = detail;
	const {
		ask, dialog,
	} = useEventDecision();
	const [choice, select] = useState<typeof event.activity>();
	const activity = activityOf(choice ?? event.activity);
	const [file, setFile] = useState<File | null>(null);
	const [selected, setSelected] = useState("");
	const [name, setName] = useState("");
	const [busy, setBusy] = useState(false);
	const [pendingUpload, setPendingUpload] = useState<number>();
	const [uploaded, setUploaded] = useState<number>();
	const [pageSize, setPageSize] = useState(50);
	const [generation, setGeneration] = useState(0);
	const library = useApi<TList<TJourney>>(
		`/journeys?id_association=eq:${event.association.id}&per_page=${pageSize}`,
		[generation],
		{ if: editable },
	);
	const available = library.data?.data.filter(j => j.file && !steps.some(s => s.journey_id === j.id)) ?? [];
	const base = `/events/${event.id}/journey-steps`;

	async function change(action: "add" | "rename" | "remove" | "activate", step?: typeof steps[number]) {
		if (busy) { return; }
		setBusy(true);
		try {
			let res;
			if (step) {
				const url = `${base}/${step.id}`;
				if (action === "remove") {
					if (!await ask({
						title: "Retirer cette étape ?",
						action: "Retirer l’étape",
						danger: true,
						description: `${step.name || step.journey.name } restera dans la bibliothèque.`,
					})) { return; }
					res = await api(url, { method: "DELETE" });
				} else if (action === "rename") {
					const label = await ask({
						title: "Renommer l’étape",
						action: "Enregistrer",
						initial: step.name ?? step.journey.name,
					});
					if (!label) { return; }
					res = await api(url, {
						method: "PATCH",
						body: { name: label },
					});
				} else {
					res = await api(`${url}/current`, { method: "PATCH" });
				}
			} else {
				let id = uploaded ?? Number(selected);
				const label = name.trim() || file?.name.replace(/\.gpx$/i, "") || available.find(j => j.id === id)?.name;
				if (!id && file) {
					const xml = new DOMParser().parseFromString(await file.text(), "application/xml");
					if (xml.documentElement.localName !== "gpx" || xml.querySelectorAll("trkpt, rtept").length < 2) {
						return toast.error("Fichier GPX invalide. Deux points au minimum sont nécessaires.");
					}
					if (pendingUpload) {
						id = pendingUpload;
					} else {
						const created = await api<TJourney>("/journeys", {
							method: "POST",
							body: {
								name: label,
								association: event.association.id,
							},
						});
						if (!created.data) { return toast.error(created.message ?? "Création impossible"); }
						({ id } = created.data);
						setPendingUpload(id);
					}
					const body = new FormData();
					body.append("file", file);
					const upload = await apiRaw(`/journeys/${id}/file`, undefined, {
						method: "POST",
						body,
					});
					if (upload.status !== 200) {
						// Only discard the empty journey created by this request on a definitive rejection.
						if ([
							400,
							413,
							415,
							422,
						].includes(upload.status)) {
							await api(`/journeys/${id}`, { method: "DELETE" });
							setPendingUpload(undefined);
						}
						return toast.error(upload.message ?? "Import interrompu. Vérifiez la bibliothèque.");
					}
					setUploaded(id);
					setPendingUpload(undefined);
				}
				if (!id) { return; }
				res = await api(base, {
					method: "POST",
					body: {
						journey_id: id,
						activity,
						name: label,
					},
				});
			}
			if (res.status !== 200) {
				doReload();
				return toast.error(res.message ?? "Étape non enregistrée");
			}
			if (!step) {
				setSelected("");
				setFile(null);
				setName("");
				setUploaded(undefined);
				setGeneration(n => n + 1);
			}
			doReload();
			toast.success("Itinéraire mis à jour");
		} catch {
			toast.error("Import interrompu. Vérifiez la bibliothèque avant de réessayer.");
		} finally {
			setBusy(false);
		}
	}

	return (
		<Card className={"space-y-4"}>
			{ dialog }
			<h2 className={"text-xl font-bold"}>Itinéraire{ steps.length > 0 && ` · ${steps.length} étape${steps.length > 1 ? "s" : ""}` }</h2>
			{ detail.callerParticipation && ([EEventStatus.Now, EEventStatus.Scheduled].includes(event.status) || event.status === EEventStatus.Pending && detail.callerParticipation.role === EEventRole.Organizer) &&
				<Button tone="secondary" onClick={openDepartures}>Départs et embranchements</Button> }
			{ steps.length > 0 && (detail.callerParticipation || editable) &&
				<div className="hb-row text-teal font-semibold">
					<Link className="ui-trigger p-3" to={`/atelier/${event.id}`}>L’atelier de parcours</Link>
					{ editable && [EEventStatus.Scheduled, EEventStatus.Pending].includes(event.status) &&
						<Link className="ui-trigger p-3" to={`/atelier/${event.id}?tab=rehearsal`}>Aperçu du programme</Link> }
					{ event.status === EEventStatus.Finished && detail.callerParticipation?.role === EEventRole.Organizer &&
						<Link className="ui-trigger p-3" to={`/atelier/${event.id}?tab=report`}>Prévu et réalisé</Link> }
				</div> }
			<DownloadStages detail={detail}/>
			{ detail.callerParticipation?.role === EEventRole.Organizer && [EEventStatus.Now, EEventStatus.Scheduled].includes(event.status) &&
				<DifficultyLink id={event.id}/> }
			{ steps.length === 0 && <p>Aucune étape prévue.</p> }
			{ steps.map(step =>
				<section key={step.id} className={"space-y-2 border-b border-surface-2 pb-4"}>
					<h3 className={"font-semibold"}>{ step.position }. { step.name || step.journey.name }
						{ step.is_current && <span className={"ml-2 text-blue"}>Étape active</span> }
					</h3>
					<JourneyThumbnail key={step.journey.id} journey={step.journey}/>
					{ step.journey.file && <FitDownload course={step.journey.id}/> }
					{ step.journey.file && <RouteActions activity={step.activity} query={`event=${event.id}&step=${step.id}`}/> }
					<p className={"flex flex-wrap items-baseline gap-x-2 gap-y-1"}>
						<span className={"break-words min-w-0"}>{ step.journey.name }</span>
						<span className={"whitespace-nowrap font-semibold text-teal"}>
							{ step.journey.totalDistance == null ?
								"Distance indisponible" :
								`${(step.journey.totalDistance / 1000).toLocaleString("fr-FR", { maximumFractionDigits: 1 }) } km` }
						</span>
						{ step.journey.totalElevationGain != null &&
							<span className={"whitespace-nowrap"}>D+ { Math.round(step.journey.totalElevationGain) } m</span> }
					</p>
					<Facts activity={activityOf(step.activity ?? event.activity)} difficulty={step.difficulty}/>
					{ editable &&
						<div className={"flex gap-2 flex-wrap"}>
							<StepEditor step={step} event={event.id} refresh={doReload}/>
							{ !step.is_current && <Button tone={"secondary"} disabled={busy} onClick={() => change("activate", step)}>Activer</Button> }
							<Button tone={"secondary"} disabled={busy} onClick={() => change("rename", step)}>Renommer</Button>
							<ButtonDanger disabled={busy} onClick={() => change("remove", step)}>Retirer</ButtonDanger>
						</div> }
				</section>) }
			{ editable &&
				<fieldset disabled={busy} className={"grid gap-3 min-w-0"}>
					<h3 className="font-semibold">Nouvelle étape</h3>
					<PracticePicker value={activity} onSelect={select}/>
					<div className="hb-row text-sm font-semibold text-teal">
						<Link className="ui-trigger p-3" to={`/roadbook?event=${event.id}&activity=${activity}`}>
							Tracer une étape
						</Link>
						<Link className="ui-trigger p-3" to={`/roadbook?generate=1&event=${event.id}&activity=${activity}`}>
							Générer une boucle
						</Link>
					</div>
					<label>Bibliothèque
						<select className={"ui-control p-2 w-full"} value={selected} disabled={!!file} onChange={e => setSelected(e.currentTarget.value)}>
							<option value={""}>Choisir un trajet</option>
							{ available.map(j => <option key={j.id} value={j.id}>{ j.name }</option>) }
						</select>
					</label>
					{ (library.data?.total_data ?? 0) > pageSize && <Button tone={"secondary"} onClick={() => setPageSize(n => n + 50)}>Afficher plus</Button> }
					{ library.status !== 0 && !library.data && <Button onClick={() => setGeneration(n => n + 1)}>Recharger la bibliothèque</Button> }
					{ activity !== "moto" && <small>Le GPX sera ajouté à la bibliothèque du club. Vérifiez les accès à vélo sur un tracé importé.</small> }
					{ !selected &&
						<div className={"flex flex-wrap gap-2 items-center"}>
							<FileInput
								placeholder={"Importer un GPX"} accept={".gpx"} value={file} setValue={(value) => {
									setFile(value);
									setPendingUpload(undefined);
									setUploaded(undefined);
								}}
							/>
							{ file &&
								<button
									type={"button"} className={"text-blue min-h-11 text-sm"} onClick={() => {
										setFile(null);
										setPendingUpload(undefined);
										setUploaded(undefined);
									}}
								>Retirer le fichier
								</button> }
						</div> }
					<input className={"ui-control p-2"} placeholder={"Nom de l’étape (facultatif)"} maxLength={100} value={name} onInput={e => setName(e.currentTarget.value)}/>
					<Button loading={busy} disabled={!selected && !file} onClick={() => change("add")}>{ uploaded ? "Réessayer l’association du trajet" : "Ajouter une étape" }</Button>
				</fieldset> }
		</Card>
	);
}
