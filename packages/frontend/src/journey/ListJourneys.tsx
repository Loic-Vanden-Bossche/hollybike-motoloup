/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Button } from "../components/Button/Button.tsx";
import {
	Link, useNavigate, useParams,
} from "react-router-dom";
import {
	useEffect, useMemo, useState,
} from "preact/hooks";
import { useSideBar } from "../sidebar/useSideBar.tsx";
import {
	api, apiRaw, apiResponseRaw,
} from "../utils/useApi.ts";
import { TAssociation } from "../types/TAssociation.ts";
import { List } from "../components/List/List.tsx";
import { Cell } from "../components/List/Cell.tsx";
import { timeToFrenchString } from "../components/Calendar/InputCalendar.tsx";
import { TJourney } from "../types/TJourney.ts";
import { Download } from "../icons/Download.tsx";
import {
	Upload,
	Trash2, Eye,
} from "lucide-preact";
import { toast } from "react-toastify";
import { useReload } from "../utils/useReload.ts";
import { FileInput } from "../components/Input/FileInput.tsx";
import { Modal } from "../components/Modal/Modal.tsx";
import { Card } from "../components/Card/Card.tsx";
import { useRef } from "react";

export function ListJourneys() {
	const { id } = useParams();
	const navigate = useNavigate();
	const isAssociationIdValid = useMemo(() => id === undefined || /^[0-9]+$/.test(id), [id]);
	const {
		reload, doReload,
	} = useReload();

	const {
		association, setAssociation,
	} = useSideBar();

	useEffect(() => {
		if (!isAssociationIdValid) {
			navigate("/not-found", { replace: true });
			return;
		}

		if (id !== undefined && (association === undefined || association.id.toString() !== id)) {
			api<TAssociation>(`/associations/${id}`).then((res) => {
				if (res.status === 200 && res.data !== undefined) {
					setAssociation(res.data);
				} else if (res.status === 404 || res.status === 400) {
					navigate("/not-found", { replace: true });
				}
			});
		}
	}, [
		id,
		setAssociation,
		association,
		isAssociationIdValid,
		navigate,
	]);

	const [removal, setRemoval] = useState<TJourney>();
	const [deleting, setDeleting] = useState(false);
	const [modal, setModal] = useState(false);
	const [uploadFile, setUploadFile] = useState<File | null>(null);
	const [journeyId, setJourneyId] = useState(-1);

	if (!isAssociationIdValid) {
		return null;
	}

	return (
		<Card>
			<List
				reload={reload}
				columns={[
					{
						name: "Nom",
						id: "journey_name",
					},
					{
						name: "Date de création",
						id: "created_at",
					},
					{
						name: "Createur",
						id: "username",
					},
					id === undefined ?
						{
							name: "Association",
							id: "name",
						} : null,
					{
						name: "Importer un fichier",
						id: "",
						width: "160px",
					},
					{
						name: "Télécharger",
						id: "",
						width: "32px",
					},
					{
						name: "Voir",
						id: "",
						width: "24px",
					},
					{
						name: "Suppr.",
						id: "",
						width: "24px",
					},
				]}
				line={(j: TJourney) => [
					<Cell>
						{ j.name }
					</Cell>,
					<Cell>
						{ timeToFrenchString(j.created_at, true) }
					</Cell>,
					<Cell>
						<Link to={`/users/${j.creator.id}`}>
							{ j.creator.username }
						</Link>
					</Cell>,
					id === undefined ?
						<Cell>
							<Link to={`/associations/${j.association.id}`}>
								{ j.association.name }
							</Link>
						</Cell> : null,
					<Cell>
						<button
							type={"button"} className={"icon-control"} aria-label={"Importer un fichier"} onClick={() => {
								setModal(true);
								setJourneyId(j.id);
							}}
						><Upload/>
						</button>
					</Cell>,
					<Cell className={"flex justify-center"}>
						{ j.file && <DownloadJourney journeyId={j.id}/> }
					</Cell>,
					<Cell>
						{ j.file &&
							<Link className={"icon-control"} aria-label={`Voir ${j.name}`} to={`/journeys/view/${ j.id}`}>
								<Eye size={16} className={"hover:text-blue transition-colors"} />
							</Link> }
					</Cell>,
					<Cell>
						<button className={"icon-control text-red"} aria-label={`Supprimer ${j.name}`} onClick={() => setRemoval(j)}><Trash2 size={18}/></button>
					</Cell>,
				]}
				baseUrl={"/journeys"}
				action={
					<Button onClick={() => navigate("/journeys/new")}><Upload size={18}/>Importer un trajet</Button>
				}
			/>
			<Modal visible={!!removal} setVisible={() => { if (!deleting) { setRemoval(undefined); } }} title={"Supprimer ce trajet ?"}>
				<p className={"break-words"}>Le trajet « { removal?.name } » sera définitivement supprimé.</p>
				<div className={"flex flex-wrap justify-end gap-3 mt-6"}>
					<Button tone={"secondary"} disabled={deleting} onClick={() => setRemoval(undefined)}>Annuler</Button>
					<Button
						tone={"danger"} loading={deleting} onClick={async () => {
							if (!removal || deleting) { return; }
							setDeleting(true);
							try {
								const res = await api(`/journeys/${removal.id}`, { method: "DELETE" });
								if (res.status === 204 || res.status === 404) {
									if (res.status === 204) { toast.success("Trajet supprimé"); } else { toast.warn(res.message); }
									setRemoval(undefined);
									doReload();
								} else { toast.error(res.message); }
							} finally { setDeleting(false); }
						}}
					>Supprimer
					</Button>
				</div>
			</Modal>
			<Modal visible={modal} setVisible={setModal} title={"Importer un fichier GPX ou GeoJSON"}>
				<div className={"gap-2 items-center"}>
					<p>Fichier</p>
					<FileInput
						placeholder={"Fichier"}
						value={uploadFile}
						setValue={setUploadFile}
						accept={".geojson,.gpx"}
					/>
					<Button
						disabled={uploadFile === null || journeyId === -1}
						onClick={() => {
							if (uploadFile) {
								const fd = new FormData();
								fd.append("file", uploadFile);
								apiRaw(`/journeys/${journeyId}/file`, undefined, {
									method: "POST",
									body: fd,
								}).then((res) => {
									if (res.status === 200) {
										toast("Fichier importer", { type: "success" });
										setModal(false);
										setJourneyId(-1);
										setUploadFile(null);
									} else {
										toast(res.message, { type: "error" });
									}
								});
							}
						}}
					>
						Importer
					</Button>
				</div>
			</Modal>
		</Card>
	);
}

function DownloadJourney(props: { journeyId: number }) {
	const downloadLink = useRef<HTMLAnchorElement>(null);
	return (
		<div>
			<button
				type={"button"} className={"icon-control"} aria-label={"Télécharger le trajet"} onClick={async () => {
					const resp = await apiResponseRaw(
						`/journeys/${props.journeyId}/file`,
						"application/gpx+xml",
						{ headers: { accept: "application/gpx+xml" }},
					);
					if (!resp.ok) { toast.error("Téléchargement impossible."); return; }
					const data = await resp.blob();
					const url = URL.createObjectURL(data);
					if (downloadLink.current) {
						downloadLink.current.href = url;
						downloadLink.current.click();
						setTimeout(() => URL.revokeObjectURL(url), 60000);
					}
				}}
			><Download/>
			</button>
			<a target={"_blank"} className={"hidden"} ref={downloadLink}/>
		</div>
	);
}
