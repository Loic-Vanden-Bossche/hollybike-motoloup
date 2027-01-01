import { Picture } from "../theme/Picture";
/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	useEffect, useState,
} from "preact/hooks";
import { Camera } from "lucide-preact";
import { Modal } from "../components/Modal/Modal.tsx";
import { TEventImage } from "../types/TEventImage.ts";
import {
	api, apiRaw,
} from "../utils/useApi.ts";
import { TList } from "../types/TList.ts";
import { Card } from "../components/Card/Card.tsx";
import { FileInput } from "../components/Input/FileInput.tsx";
import { Button } from "../components/Button/Button.tsx";
import { useReload } from "../utils/useReload.ts";
import { toast } from "react-toastify";

import { useEventDecision } from "./EventDecision";
import {
	Tabs, useAction,
} from "../club/shared";
import type { TEventCallerParticipation } from "../types/TEventCallerParticipation";
interface EventGalleryProps {
	participation?: TEventCallerParticipation | null;
	eventId: number;
	onChange: () => void;
}

export function EventGallery(props: EventGalleryProps) {
	const {
		reload, doReload,
	} = useReload();
	const {
		ask, dialog,
	} = useEventDecision();
	const [filter, setFilter] = useState<"all" | "mine">("all");
	const privacy = useAction();
	const shared = props.participation?.isImagesPublic;
	const reset = () => {
		setPage(0);
		setDone(false);
		setImages({});
		doReload();
	};
	const [images, setImages] = useState<Record<number, TEventImage>>({});
	const [page, setPage] = useState(0);
	const [file, setFile] = useState<File | null>(null);
	const [done, setDone] = useState(false);
	const [busy, setBusy] = useState(true);
	const [failed, setFailed] = useState(false);
	const [preview, setPreview] = useState<TEventImage>();
	const [uploading, setUploading] = useState(false);
	useEffect(() => {
		let current = true;
		setBusy(true);
		setFailed(false);
		api<TList<TEventImage>>(`/events/images${filter === "mine" ? "/me" : ""}?per_page=20&page=${page}&sort=upload_date_time.desc&id_event=eq:${props.eventId}`).then((res) => {
			if (!current) {
				return;
			}
			if (res.status === 200 && res.data) {
				const batch = res.data.data;
				setImages((previous) => {
					const next: Record<number, TEventImage> = page === 0 ? {} : { ...previous };
					for (const image of batch) {
						next[image.id] = image;
					}
					return next;
				});
				setDone(page + 1 >= res.data.total_page || batch.length === 0);
			} else {
				setFailed(true);
			}
			setBusy(false);
		});
		return () => {
			current = false;
		};
	}, [
		props.eventId,
		filter,
		page,
		reload,
	]);

	const photos = Object.values(images).sort((a, b) => b.id - a.id);

	return (
		<Card className={"overflow-hidden flex flex-col min-h-96 max-h-[36rem] grid-flow-row"}>
			<div className={"flex flex-wrap justify-between gap-4 items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>Galerie</h2>
				<div className={"flex flex-wrap items-center gap-2"}>
					<FileInput accept={"image/*"} value={file} placeholder={"Ajouter une image"} setValue={setFile} />
					<Button
						loading={uploading}
						disabled={file === null}
						onClick={() => {
							if (file !== null && !uploading) {
								setUploading(true);
								const fd = new FormData();
								fd.append("images", file);
								apiRaw(`/events/${props.eventId}/images`, undefined, {
									body: fd,
									method: "POST",
									if: props.eventId !== -1,
								})
									.then((res) => {
										if (res.status === 201) {
											toast("Image ajoutée", { type: "success" });
											setPage(0);
											setDone(false);
											setFile(null);
											props.onChange();
											doReload();
										} else {
											toast.error(res.message ?? "Impossible d’ajouter la photo");
										}
									})
									.finally(() => setUploading(false));
							}
						}}
					>
						Valider
					</Button>
				</div>
			</div>
			{ dialog }
			<div className="hb-between mb-3">
				<Tabs
					current={filter}
					items={{
						all: "Toutes",
						mine: "Mes photos",
					}}
					onSelect={(v) => {
						setFilter(v);
						reset();
					}}
				/>
				{ props.participation &&
					<Button
						tone="secondary"
						disabled={privacy.busy}
						onClick={async () => {
							if (
								await ask({
									title: shared ? "Limiter aux inscrits ?" : "Partager avec l’association ?",
									description: shared ?
										"Seuls les inscrits verront vos photos. Elles resteront disponibles dans leur film souvenir." :
										"Toute l’association verra vos photos. Les inscrits pourront les retrouver dans leur film souvenir.",
									action: shared ? "Limiter aux inscrits" : "Partager",
								})
							) {
								void privacy.run(
									`/events/${props.eventId}/participations/images-visibility`,
									{ is_images_public: !shared },
									() => {
										props.onChange();
										reset();
									},
									"PATCH",
								);
							}
						}}
					>
						{ shared ? "Limiter aux inscrits" : "Partager avec l’association" }
					</Button> }
			</div>
			<div className={"overflow-y-auto grow flex flex-col gap-3"}>
				{ photos.length === 0 && !busy && !failed &&
					<div role={"status"} className={"m-auto py-6 text-center"}>
						<span className={"empty-icon"}>
							<Camera size={26} />
						</span>
						<h3 className={"mt-3"}>Aucune photo pour le moment</h3>
						<p className={"mt-1 text-subtext-1 text-sm"}>
							{ filter === "mine" ?
								"Ajoutez une photo à votre galerie." :
								"Ajoutez la première photo de cette sortie." }
						</p>
					</div> }
				<div className={"grid grid-cols-2 sm:grid-cols-3 gap-2"}>
					{ photos.map((image, index) =>
						<button
							key={image.id}
							className={"rounded-xl overflow-hidden aspect-square"}
							onClick={() => setPreview(image)}
						>
							<Picture
								loading={"lazy"}
								className={
									"w-full h-full object-cover motion-safe:transition-transform motion-safe:hover:scale-105"
								}
								alt={`Agrandir la photo ${index + 1}`}
								src={image.url}
							/>
						</button>) }
				</div>
				{ failed && <p role={"alert"}>Impossible de charger les photos.</p> }
				{ (failed || !done) &&
					<Button tone={"secondary"} loading={busy} onClick={() => failed ? doReload() : setPage(p => p + 1)}>
						{ failed ? "Réessayer" : busy ? "Chargement…" : "Voir plus de photos" }
					</Button> }
			</div>
			<Modal
				title={"Photo de la sortie"}
				visible={!!preview}
				setVisible={() => setPreview(undefined)}
				width={"photo-dialog"}
			>
				{ preview &&
					<Picture
						className={"rounded-xl max-h-[68dvh] w-full object-contain"}
						src={preview.url}
						alt={"Photo de la sortie"}
					/> }
				{ filter === "mine" && preview &&
					<Button
						tone="danger"
						onClick={async () => {
							const { id } = preview;
							setPreview(undefined);
							if (
								!await ask({
									title: "Supprimer cette photo ?",
									description:
										"Elle sera retirée de la sortie et des futurs films. Cette opération est définitive.",
									action: "Supprimer",
									danger: true,
								})
							) { return; }
							const result = await api(`/events/images/${ id}`, { method: "DELETE" });
							if (result.status === 204) {
								props.onChange();
								reset();
								toast.success("Photo supprimée");
							} else { toast.error("Impossible de supprimer cette photo."); }
						}}
					>
						Supprimer ma photo
					</Button> }
			</Modal>
		</Card>
	);
}
