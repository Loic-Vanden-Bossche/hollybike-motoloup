/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { ClubLogo } from "../ClubIdentity";
import { useUser } from "../../user/useUser.tsx";
import { useEffect } from "preact/hooks";
import { useNavigate } from "react-router-dom";
import { TAssociation } from "../../types/TAssociation.ts";
import { List } from "../../components/List/List.tsx";
import { Cell } from "../../components/List/Cell.tsx";
import { Link } from "react-router-dom";
import { Button } from "../../components/Button/Button.tsx";
import { useSideBar } from "../../sidebar/useSideBar.tsx";
import { Card } from "../../components/Card/Card.tsx";
import { EAssociationStatusToString } from "../../types/EAssociationStatus.ts";

export function ListAssociations() {
	const { user } = useUser();
	const navigate = useNavigate();
	const { setAssociation } = useSideBar();

	useEffect(() => {
		setAssociation(undefined);
	}, [setAssociation]);

	useEffect(() => {
		if (user?.scope !== "Root") {
			navigate("/");
		}
	}, [user, navigate]);

	return (
		<Card>
			<List
				action={
					<Button onClick={() => navigate("/associations/new")}>
						Créer une association
					</Button>
				}
				baseUrl={"/associations"} columns={[
					{
						name: "Nom",
						id: "name",
					},
					{
						name: "Statut",
						id: "status",
					},
					{
						name: "Image",
						id: "profile_picture",
					},
				]}
				line={(d: TAssociation) => [
					<Cell><Link className={"record-link"} to={`/associations/${d.id}`}>{ d.name }</Link></Cell>,
					<Cell>{ EAssociationStatusToString(d.status) }</Cell>,
					<Cell>
						<ClubLogo club={d} fallback={<p>Aucune image</p>}/>
					</Cell>,
				]}
			/>
		</Card>
	);
}
