/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { ConfProps } from "./Conf.tsx";
import { Trash2 } from "lucide-preact";
import { Card } from "../components/Card/Card.tsx";
import { Input } from "../components/Input/Input.tsx";

export function ConfLocal(props: ConfProps) {
	const {
		conf, setConf,
	} = props;

	return (
		<Card>
			<div className={"flex justify-between"}>
				<h1 className={"text-xl pb-4"}>Local</h1>
				<button
					type={"button"} className={"icon-control text-red shrink-0"} aria-label={"Vider les champs · Local"} onClick={() => setConf(prev => ({
						...prev,
						storage: {
							...prev?.storage,
							localPath: undefined,
						},
					}))}
				><Trash2 size={18}/>
				</button>
			</div>
			<div className={"grid grid-cols-1 sm:grid-cols-2 gap-2 items-center"}>
				<label className={"text-sm font-medium text-subtext-1"} for={"ConfLocal-1"}>Chemin local</label>
				<Input
					id={"ConfLocal-1"}
					onInput={e => setConf(prev => (
						{
							...prev,
							storage: {
								...prev?.storage,
								localPath: e.currentTarget.value,
							},
						}
					))} value={conf?.storage?.localPath ?? ""}
				/>
			</div>
		</Card>
	);
}
