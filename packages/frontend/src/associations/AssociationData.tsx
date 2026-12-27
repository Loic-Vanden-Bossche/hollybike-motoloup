/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { Card } from "../components/Card/Card.tsx";
import { useApi } from "../utils/useApi.ts";
import { TAssociation } from "../types/TAssociation.ts";
import { TAssociationData } from "../types/TAssociationData.ts";
import { Feedback } from "../club/shared.tsx";
import { useReload } from "../utils/useReload.ts";

export function AssociationData({ association }: { association: TAssociation }) {
	const {
		reload, doReload,
	} = useReload();
	const {
		data, status,
	} = useApi<TAssociationData>(`/associations/${association.id}/data`, [reload]);
	if (!data) {
		return <Card><Feedback status={status} retry={doReload}/></Card>;
	}
	return (
		<Card className={"w-full grid grid-cols-[1fr_auto] content-start gap-4"}>
			<p className="text-sm text-subtext-1">Utilisateurs</p><p className="text-sm font-semibold text-text">{ data.total_user }</p>
			<p className="text-sm text-subtext-1">Événements</p><p className="text-sm font-semibold text-text">{ data.total_event }</p>
			<p className="text-sm text-subtext-1">Balades</p><p className="text-sm font-semibold text-text">{ data.total_event_with_journey }</p>
			<p className="text-sm text-subtext-1">Trajets</p><p className="text-sm font-semibold text-text">{ data.total_journey }</p>
		</Card>
	);
}
