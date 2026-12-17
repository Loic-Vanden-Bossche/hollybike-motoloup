/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
interface CheckBoxProps {
	label: string,
	checked: boolean,
	toggle: () => void
}

export function CheckBox(props: CheckBoxProps) {
	return (
		<label className={"inline-grid place-items-center w-11 h-11 cursor-pointer"}>
			<input type={"checkbox"} className={"w-5 h-5 cursor-pointer"} aria-label={props.label} checked={props.checked} onChange={props.toggle}/>
		</label>
	);
}
