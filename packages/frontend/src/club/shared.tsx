import type { ComponentChildren } from "preact";
import {
	useState, useRef, useEffect,
} from "preact/hooks";
import { toast } from "react-toastify";
import { Button } from "../components/Button/Button";
import { api } from "../utils/useApi";

export const dateLabel = (t: number, time = true) =>
	new Date(t).toLocaleString("fr-FR", {
		dateStyle: "medium",
		timeStyle: time ? "short" : undefined,
	});
export function problem(status: number) {
	switch (status) {
		case -1:
			return "Connexion interrompue. Réessayez.";
		case 400:
			return "Vérifiez les informations saisies.";
		case 403:
			return "Votre compte ne permet pas cette action.";
		case 404:
			return "Cet élément n’est plus disponible.";
		case 409:
			return "Un autre membre a modifié ces données. Actualisez avant de continuer.";
		case 413:
			return "Le fichier est trop volumineux.";
		case 429:
			return "Trop de demandes. Réessayez dans quelques instants.";
		default:
			return "Service indisponible. Réessayez dans un instant.";
	}
}
export function Feedback({
	status, retry,
}: {
	status: number;
	retry: () => void
}) {
	return status === 0 ?
		<p role="status">Chargement…</p> :
		<div role="alert" className="hb-row">
			<span>{ problem(status) }</span>
			<Button tone="secondary" onClick={retry}>
				Réessayer
			</Button>
		</div>;
}
export function useAction() {
	const [busy, setBusy] = useState(false);
	const lock = useRef(false);
	const active = useRef(true);
	useEffect(() => {
		active.current = true;
		return () => {
			active.current = false;
		};
	}, []);
	async function run<T>(url: string, body: unknown, success: (data: T) => void, method = "POST") {
		if (lock.current) {
			return;
		}
		lock.current = true;
		setBusy(true);
		try {
			const result = await api<T>(url, {
				method,
				body,
			});
			if (!active.current) {
				return;
			}
			if (!result.data) {
				toast.error(problem(result.status));
				return;
			}
			success(result.data);
		} finally {
			lock.current = false;
			if (active.current) {
				setBusy(false);
			}
		}
	}
	return {
		busy,
		run,
	};
}
export function Field({
	name, children,
}: {
	name: string;
	children: ComponentChildren
}) {
	return (
		<label className="hb-field">
			<span>{ name }</span>
			{ children }
		</label>
	);
}
export function Tabs<T extends string>({
	items,
	current,
	onSelect,
}: {
	items: Record<T, string>;
	current: T;
	onSelect: (v: T) => void;
}) {
	return (
		<div className="hb-tabs">
			{ (Object.keys(items) as T[]).map(k =>
				<button type="button" key={k} aria-pressed={k === current} onClick={() => onSelect(k)}>
					{ items[k] }
				</button>) }
		</div>
	);
}
export function download(blob: Blob, name: string) {
	const link = document.createElement("a");
	link.href = URL.createObjectURL(blob);
	link.download = name;
	link.click();
	setTimeout(() => URL.revokeObjectURL(link.href), 30000);
}
export function base64(blob: Blob): Promise<string> {
	return new Promise((resolve, reject) => {
		const reader = new FileReader();
		reader.onload = () => resolve(String(reader.result).split(",")[1]);
		reader.onerror = reject;
		reader.readAsDataURL(blob);
	});
}
export async function picture(file: File) {
	if (!/^image\/(png|jpeg|webp)$/.test(file.type) || file.size > 16000000) {
		throw new Error("Choisissez une image JPG, PNG ou WebP de moins de 16 Mo.");
	}
	const image = await createImageBitmap(file);
	try {
		const canvas = document.createElement("canvas");
		for (const size of [
			1200,
			840,
			560,
			360,
		]) {
			const ratio = Math.min(1, size / Math.max(image.width, image.height));
			canvas.width = Math.max(1, Math.round(image.width * ratio));
			canvas.height = Math.max(1, Math.round(image.height * ratio));
			canvas.getContext("2d")?.drawImage(image, 0, 0, canvas.width, canvas.height);
			const jpeg = await new Promise<Blob | null>(resolve => canvas.toBlob(resolve, "image/jpeg", 0.82));
			if (jpeg && jpeg.size <= 196608) {
				return await base64(jpeg);
			}
		}
		throw new Error("Choisissez une image plus petite.");
	} finally {
		image.close();
	}
}
