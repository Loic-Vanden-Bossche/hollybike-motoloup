import {
	useState, useRef, useEffect,
} from "preact/hooks";
import { toast } from "react-toastify";
import { Download } from "lucide-preact";
import { Button } from "../components/Button/Button";
import { apiResponseRaw } from "../utils/useApi";
import { download } from "../club/shared";
import { useUser } from "../user/useUser";

export function FitDownload({
	course, record,
}: {
	course?: number;
	record?: string
}) {
	const { user } = useUser();
	const controller = useRef<AbortController | null>(null);
	const [busy, wait] = useState(false);
	const path = course ? `/season/course/${course}` : `/season/export?key=${encodeURIComponent(record ?? "")}`;
	useEffect(() => {
		wait(false);
		return () => controller.current?.abort();
	}, [path, user?.id]);
	async function save() {
		if (busy) {
			return;
		}
		const request = new AbortController();
		controller.current = request;
		const { signal } = request;
		wait(true);
		try {
			const response = await apiResponseRaw(path, undefined, { signal });
			if (!response.ok) {
				throw new Error();
			}
			const file = await response.blob();
			if (!file.size) {
				throw new Error();
			}
			if (!signal.aborted) {
				download(file, `HollyBike-${course ? `parcours-${course}` : "activite"}.fit`);
			}
		} catch {
			if (!signal.aborted) {
				toast.error("Export FIT indisponible. Vérifiez le tracé et vos droits d’accès.");
			}
		} finally {
			if (!signal.aborted) {
				wait(false);
			}
		}
	}
	return (
		<Button tone="secondary" loading={busy} onClick={save}>
			<Download size={16} />
			{ course ? "Exporter le parcours FIT" : "Exporter l’activité FIT" }
		</Button>
	);
}
