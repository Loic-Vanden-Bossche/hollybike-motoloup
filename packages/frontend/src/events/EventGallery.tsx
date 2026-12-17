/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	useEffect, useState,
} from "preact/hooks";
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

interface EventGalleryProps {
	eventId: number,
	onChange: () => void
}

export function EventGallery(props: EventGalleryProps) {
	const {
		reload, doReload,
	} = useReload();
	const [images, setImages] = useState<Record<number, TEventImage>>({});
	const [page, setPage] = useState(0);
	const [file, setFile] = useState<File | null>(null);
	const [done, setDone] = useState(false);
	const [uploading, setUploading] = useState(false);
	useEffect(() => {
		api<TList<TEventImage>>(
			`/events/images?per_page=20&page=${page}&sort=upload_date_time.desc&id_event=eq:${props.eventId}`,
			{ if: props.eventId !== -1 && !done },
		).then((res) => {
			if (res.status === 200 && res.data) {
				const tmp = { ...images };
				res.data.data.forEach((i) => {
					tmp[i.id] = i;
				});
				if (res.data.data.length === 0) {
					setDone(true);
				}
				setImages(tmp);
			}
		});
	}, [
		props.eventId,
		setImages,
		page,
		reload,
	]);
	return (
		<Card className={"overflow-hidden flex flex-col min-h-96 max-h-[36rem] grid-flow-row"}>
			<div className={"flex flex-wrap justify-between gap-4 items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>Galerie</h2>
				<div className={"flex flex-wrap items-center gap-2"}>
					<FileInput value={file} placeholder={"Ajouter une image"} setValue={setFile}/>
					<Button
						loading={uploading} disabled={file === null} onClick={() => {
							if (file !== null && !uploading) {
								setUploading(true);
								const fd = new FormData();
								fd.append("images", file);
								apiRaw(`/events/${props.eventId}/images`, undefined, {
									body: fd,
									method: "POST",
									if: props.eventId !== -1,
								}).then((res) => {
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
								}).finally(() => setUploading(false));
							}
						}}
					>Valider
					</Button>
				</div>
			</div>
			<div
				className={"overflow-y-auto grow grid grid-cols-2 gap-2"} onScroll={(e) => {
					const bottom = e.currentTarget.scrollHeight - e.currentTarget.scrollTop <= e.currentTarget.clientHeight + 1;
					if (bottom && ! done) {
						setPage(prev => prev + 1);
					}
				}}
			>
				<div>
					{ Object.values(images).filter((_image, i) => i % 2 === 0).map(i =>
						<img className={"rounded-xl w-full"} src={i.url}/>) }
				</div>
				<div className={"flex flex-col gap-2"}>
					{ Object.values(images).filter((_image, i) => i % 2 === 1).map(i =>
						<img className={"rounded-xl w-full"} src={i.url}/>) }
				</div>

			</div>
		</Card>
	);
}
