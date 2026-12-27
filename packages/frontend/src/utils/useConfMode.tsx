/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	ComponentChildren, createContext,
} from "preact";
import { useContext } from "preact/hooks";
import { useApi } from "./useApi.ts";
import { useReload } from "./useReload.ts";
import { TConfDone } from "../types/GConfDone.ts";
import { TOnPremise } from "../types/TOnPremise.ts";

interface ConfModeContext {
	confMode?: boolean,
	configurationStatus: number,
	onPremise?: boolean,
	installationStatus: number,
	reloadConfMode: () => void
}

const ConfMode = createContext<ConfModeContext>({
	confMode: undefined,
	configurationStatus: 0,
	installationStatus: 0,
	reloadConfMode: () => {},
});

export const useConfMode = () => useContext(ConfMode);

interface ConfModeProviderProps { children: ComponentChildren }

export function ConfModeProvider(props: ConfModeProviderProps) {
	const {
		reload, doReload,
	} = useReload();

	const apiConfMode = useApi<TConfDone>("/conf-done", [reload]);
	const installation = useApi<TOnPremise>("/on-premise", [reload]);

	return (
		<ConfMode.Provider
			value={{
				confMode: apiConfMode.data?.conf_done,
				configurationStatus: apiConfMode.status,
				onPremise: installation.data?.is_on_premise,
				installationStatus: installation.status,
				reloadConfMode: doReload,
			}}
		>
			{ props.children }
		</ConfMode.Provider>
	);
}
