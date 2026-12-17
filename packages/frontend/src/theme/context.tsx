/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	ComponentChildren, createContext,
} from "preact";
import {
	useCallback,
	useContext, useState,
} from "preact/hooks";

import { useSystemDarkMode } from "../utils/systemDarkMode.ts";
import { themes } from "./palette.ts";

export type Theme = "os" | "light" | "dark";

interface ThemeContext {
	dark: boolean,
	palette: typeof themes.day,
	theme: Theme,
	set: (theme: Theme) => void,
}

const Theme = createContext<ThemeContext>( {
	theme: "os",
	dark: false,
	palette: themes.day,
	set: (_theme: Theme) => {},
} );

export function useTheme() {
	return useContext(Theme);
}

interface ThemeProps { children: ComponentChildren }

export function ThemeContextProvider(props: ThemeProps) {
	const [theme, setTheme] = useState<Theme>(() => {
		const saved = localStorage.getItem("theme");
		return saved === "dark" || saved === "light" ? saved : "os";
	});
	const systemDark = useSystemDarkMode();
	const dark = theme === "os" ? systemDark : theme === "dark";

	const set = useCallback((theme: Theme) => {
		setTheme(theme);
		localStorage.setItem("theme", theme);
	}, []);

	return (
		<Theme.Provider
			value={{
				theme,
				dark,
				palette: dark ? themes.night : themes.day,
				set,
			}}
		>
			{ props.children }
		</Theme.Provider>
	);
}
