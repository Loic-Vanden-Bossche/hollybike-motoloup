/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import {
	api, useApi,
} from "../utils/useApi.ts";
import { Button } from "../components/Button/Button.tsx";
import {
	useEffect, useState,
} from "preact/hooks";
import { TConf } from "../types/TConf.ts";
import { ConfDB } from "./ConfDB.tsx";
import { ConfSecurity } from "./ConfSecurity.tsx";
import { ConfSMTP } from "./ConfSMTP.tsx";
import { ConfS3 } from "./ConfS3.tsx";
import { ConfFTP } from "./ConfFTP.tsx";
import { ConfLocal } from "./ConfLocal.tsx";
import { toast } from "react-toastify";
import { Navigate } from "react-router-dom";
import { Feedback } from "../club/shared";
import { useConfMode } from "../utils/useConfMode.tsx";
import { useReload } from "../utils/useReload.ts";

export interface ConfProps {
	conf?: TConf
	setConf: (value: (prev: TConf | undefined) => TConf | undefined) => void
	baseConf?: TConf
}

export function Conf() {
	const {
		reload, doReload,
	} = useReload();
	const [conf, setConf] = useState<TConf>();
	const {
		onPremise, installationStatus, reloadConfMode,
	} = useConfMode();
	const confAPI = useApi<TConf>("/conf", [reload], { if: onPremise === true });
	const [loading, setLoading] = useState(false);

	useEffect(() => {
		setConf(confAPI.data);
	}, [setConf, confAPI]);

	if (onPremise === false) { return <Navigate to="/" replace/>; }
	if (onPremise === undefined) { return <Feedback status={installationStatus} retry={reloadConfMode}/>; }
	if (!confAPI.data) { return <Feedback status={confAPI.status} retry={doReload}/>; }

	return (
		<div className={"flex gap-5 flex-col"}>
			<div className={"grid grid-cols-1 xl:grid-cols-2 gap-5 items-start"}>
				<ConfDB conf={conf} setConf={setConf} baseConf={confAPI.data}/>
				<ConfSecurity conf={conf} setConf={setConf} baseConf={confAPI.data}/>
				<ConfSMTP conf={conf} setConf={setConf} baseConf={confAPI.data}/>
			</div>
			<div className={"grid grid-cols-1 xl:grid-cols-2 gap-5 items-start"}>
				<ConfS3 conf={conf} setConf={setConf} baseConf={confAPI.data}/>
				<ConfFTP conf={conf} setConf={setConf} baseConf={confAPI.data}/>
				<ConfLocal conf={conf} setConf={setConf} baseConf={confAPI.data}/>
			</div>
			<div className={"ui-glass-panel flex flex-wrap gap-4 items-center justify-between p-4"}>
				<p className={"text-sm text-subtext-1"}>L’enregistrement redémarre le serveur.</p>
				<Button
					disabled={!conf}
					loading={loading}
					onClick={() => {
						setLoading(true);
						api<TConf>(
							"/conf",
							{
								method: "PUT",
								body: conf,
							},
						).then((res) => {
							if (res.status === 200) {
								doReload();
								toast("Configuration sauvegardée. Redémarrage du serveur", { type: "success" });
								api("/restart", { method: "DELETE" }).then(() => {
									setTimeout(() => {
										reloadConfMode();
										setLoading(false);
									}, 2000);
								});
							} else {
								toast(`Erreur: ${res.message}`, { type: "error" });
								setLoading(false);
							}
						});
					}}
				>
					Enregistrer et redémarrer
				</Button>
			</div>
		</div>
	);
}
