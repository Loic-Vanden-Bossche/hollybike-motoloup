/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { ConfProps } from "./Conf.tsx";
import {
	Trash2, Eye, EyeOff,
} from "lucide-preact";
import { useState } from "preact/hooks";
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";

export function ConfS3(props: ConfProps) {
	const {
		conf, setConf,
	} = props;

	const [visiblePassword, setVisiblePassword] = useState(false);

	return (
		<Card>
			<div className={"flex justify-between items-center mb-4"}>
				<h2 className={"text-xl font-bold tracking-tight"}>S3</h2>
				<button
					type={"button"} className={"icon-control text-red shrink-0"} aria-label={"Vider les champs · S3"} onClick={() => setConf(prev => ({
						...prev,
						storage: {
							...prev?.storage,
							s3Url: undefined,
							s3Bucket: undefined,
							s3Region: undefined,
							s3Username: undefined,
							s3Password: undefined,
						},
					}))}
				><Trash2 size={18}/>
				</button>
			</div>
			<div className={"grid grid-cols-1 sm:grid-cols-2 gap-4 items-center"}>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfS3-1"}>URL</label>
				<Input
					id={"ConfS3-1"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								s3Url: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.s3Url ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfS3-2"}>Bucket</label>
				<Input
					id={"ConfS3-2"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								s3Bucket: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.s3Bucket ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfS3-3"}>Region</label>
				<Input
					id={"ConfS3-3"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								s3Region: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.s3Region ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfS3-4"}>Utilisateur</label>
				<Input
					id={"ConfS3-4"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								s3Username: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.s3Username ?? ""}
				/>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfS3-5"}>Mot de passe</label>
				<Input
					id={"ConfS3-5"}
					type={visiblePassword ? "text" : "password"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								s3Password: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.s3Password ?? ""}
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
