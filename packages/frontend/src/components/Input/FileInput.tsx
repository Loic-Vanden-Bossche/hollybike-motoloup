/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	Dispatch, StateUpdater, useId,
} from "preact/hooks";
import {
	Upload, Paperclip,
} from "lucide-preact";
import { clsx } from "clsx";

interface FileInputProps {
	placeholder?: string,
	accept?: string,
	id?: string,
	value: File | null
	setValue: Dispatch<StateUpdater<File | null>>,
	className?: string
}

export function FileInput(props: FileInputProps) {
	const autoId = useId();
	const id = props.id ?? autoId;
	const Icon = props.value ? Paperclip : Upload;
	return (
		<label className={clsx("ui-control file-picker", props.className)} for={id}>
			<Icon size={18} className={"text-blue shrink-0"}/>
			<span className={"truncate"}>{ props.value?.name ?? props.placeholder ?? "Ajouter un fichier" }</span>
			<input
				id={id} type={"file"} className={"sr-only"} accept={props.accept}
				aria-label={props.placeholder ?? "Ajouter un fichier"}
				onChange={(e) => {
					const file = e.currentTarget.files?.[0];
					if (file) { props.setValue(file); }
					e.currentTarget.value = "";
				}}
			/>
		</label>
	);
}
