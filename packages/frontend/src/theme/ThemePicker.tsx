import {
	Monitor, Moon, Sun,
} from "lucide-preact";
import { useTheme } from "./context.tsx";

const options = [
	[
		"light",
		Sun,
		"Clair",
	],
	[
		"dark",
		Moon,
		"Sombre",
	],
	[
		"os",
		Monitor,
		"Système",
	],
] as const;

export function ThemePicker() {
	const {
		theme, set,
	} = useTheme();
	return (
		<div className={"theme-picker"} role={"group"} aria-label={"Thème"}>
			{ options.map(([
				value,
				Icon,
				label,
			]) =>
				<button key={value} type={"button"} aria-pressed={theme === value} aria-label={label} title={label} onClick={() => set(value)}>
					<Icon size={17} aria-hidden={"true"}/>
				</button>) }
		</div>
	);
}
