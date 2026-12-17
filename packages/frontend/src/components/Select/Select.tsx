/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { useState } from "preact/hooks";
import { ChevronDown } from "lucide-preact";

export interface Option {
	value: string | number,
	name: string
}

interface SelectProps {
	label: string,
	options: Option[],
	placeholder?: string,
	default?: string | number,
	value?: string | number,
	onChange?: (value: string | number | undefined) => void,
	disabled?: boolean,
	searchable?: boolean,
	searchPlaceHolder?: string
}

export function Select(props: SelectProps) {
	const [search, setSearch] = useState("");
	const query = props.searchable ? search.trim().toLocaleLowerCase() : "";
	const current = props.value ?? props.default;
	const options = props.options.filter(o => o.value === current || o.name.toLocaleLowerCase().includes(query));
	const selected = options.find(o => o.value === current);

	return (
		<div className={"min-w-0 grid gap-2"}>
			{ props.searchable &&
				<input
					type={"search"} className={"ui-control p-2.5 min-w-0 w-full"} value={search}
					disabled={props.disabled} placeholder={props.searchPlaceHolder ?? "Filtrer les choix…"}
					aria-label={`Filtrer · ${props.label}`} onInput={e => setSearch(e.currentTarget.value)}
				/> }
			<div className={"relative"}>
				<select
					aria-label={props.label} disabled={props.disabled}
					className={"ui-control appearance-none w-full min-h-11 pl-3 pr-9 py-2.5"}
					value={selected?.value ?? ""}
					onChange={(e) => {
						const option = options.find(o => String(o.value) === e.currentTarget.value);
						if (option) { props.onChange?.(option.value); setSearch(""); }
					}}
				>
					<option value={""} disabled>{ props.placeholder ?? "Choisir…" }</option>
					{ options.map(o => <option key={o.value} value={o.value}>{ o.name }</option>) }
				</select>
				<ChevronDown className={"absolute top-1/2 right-3 -translate-y-1/2 pointer-events-none"} size={16}/>
			</div>
			{ query && !options.some(o => o.name.toLocaleLowerCase().includes(query)) && <small role={"status"}>Aucun résultat</small> }
		</div>
	);
}
