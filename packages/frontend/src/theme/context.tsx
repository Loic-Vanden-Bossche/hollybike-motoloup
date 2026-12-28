/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	ComponentChildren, createContext,
} from "preact";
import {
	useCallback,
	useContext, useState, useMemo,
} from "preact/hooks";

import { useSystemDarkMode } from "../utils/systemDarkMode.ts";
import { useUser } from "../user/useUser";
import {
	themes, clubTheme,
} from "./palette.ts";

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

	const brand = useUser().user?.association?.brand;
	const palette = useMemo(() => clubTheme(dark, dark ? brand?.night : brand?.day, brand?.style), [dark, brand]);
	const set = useCallback((theme: Theme) => {
		setTheme(theme);
		localStorage.setItem("theme", theme);
	}, []);

	return (
		<Theme.Provider
			value={{
				theme,
				dark,
				palette,
				set,
			}}
		>
			{ props.children }
		</Theme.Provider>
	);
}
