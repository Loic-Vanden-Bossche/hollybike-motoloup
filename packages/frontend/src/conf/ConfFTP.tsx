/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { ConfProps } from "./Conf.tsx";
import {
	Eye,
	EyeOff,
	Trash2,
} from "lucide-preact";
import { useState } from "preact/hooks";
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";

export function ConfFTP(props: ConfProps) {
	const {
		conf, setConf,
	} = props;

	const [visiblePassword, setVisiblePassword] = useState(false);

	return (
		<Card>
			<div className={"flex justify-between"}>
				<h1 className={"text-xl pb-4"}>FTP</h1>
				<button
					type={"button"} className={"icon-control text-red shrink-0"} aria-label={"Vider les champs · FTP"} onClick={() => setConf(prev => ({
						...prev,
						storage: {
							...prev?.storage,
							ftpServer: undefined,
							ftpDirectory: undefined,
							ftpUsername: undefined,
							ftpPassword: undefined,
						},
					}))}
				><Trash2 size={18}/>
				</button>
			</div>
			<div className={"grid grid-cols-1 sm:grid-cols-2 gap-2 items-center"}>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfFTP-1"}>URL</label>
				<Input
					id={"ConfFTP-1"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								ftpServer: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.ftpServer ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfFTP-2"}>Chemin distant</label>
				<Input
					id={"ConfFTP-2"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								ftpDirectory: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.ftpDirectory ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfFTP-3"}>Utilisateur</label>
				<Input
					id={"ConfFTP-3"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								ftpUsername: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.ftpUsername ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfFTP-4"}>Mot de passe</label>
				<Input
					id={"ConfFTP-4"}
					type={visiblePassword ? "text" : "password"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								ftpPassword: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.ftpPassword ?? ""}
					onFocusIn={(e) => {
						if (e.currentTarget.value === "******") {
							setConf(prev => (
								{
									...prev,
									db: {
										...prev?.db,
										password: "",
									},
								}
							));
						}
					}}
					onFocusOut={(e) => {
						if (e.currentTarget.value === "" && props.baseConf?.db?.password === "******") {
							setConf(prev => (
								{
									...prev,
									db: {
										...prev?.db,
										password: "******",
									},
								}
							));
						}
					}}
					rightIcon={visiblePassword ?
						<button type={"button"} className={"icon-control"} aria-label={"Masquer la valeur"} onClick={() => setVisiblePassword(false)}><EyeOff/></button> :
						<button type={"button"} className={"icon-control"} aria-label={"Afficher la valeur"} onClick={() => setVisiblePassword(true)}><Eye/></button>}
				/>
			</div>
		</Card>
	);
}
