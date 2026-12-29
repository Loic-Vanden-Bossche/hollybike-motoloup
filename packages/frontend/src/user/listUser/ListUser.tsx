/*
  Hollybike Back-office web application
  Made by MacaronFR (Denis TURBIEZ) and enzoSoa (Enzo SOARES)
*/
import { useUser } from "../useUser";
import { List } from "../../components/List/List.tsx";
import { TUser } from "../../types/TUser.ts";
import { Cell } from "../../components/List/Cell.tsx";
import {
	Link, useNavigate, useParams,
} from "react-router-dom";
import { useSideBar } from "../../sidebar/useSideBar.tsx";
import { api } from "../../utils/useApi.ts";
import { TAssociation } from "../../types/TAssociation.ts";
import {
	useEffect, useMemo,
} from "preact/hooks";
import { equals } from "../../utils/equals.ts";
import { Card } from "../../components/Card/Card.tsx";
import { EUserStatusToString } from "../../types/EUserStatus.ts";
import { EUserScopeToString } from "../../types/EUserScope.ts";

export function ListUser() {
	const {
		association, setAssociation,
	} = useSideBar();

	const { id } = useParams();
	const { user }=useUser();
	const navigate = useNavigate();
	const isAssociationIdValid = useMemo(() => id === undefined || /^[0-9]+$/.test(id), [id]);

	useEffect(() => {
		if (!isAssociationIdValid) {
			navigate("/not-found", { replace: true });
			return;
		}

		if (id && (association === undefined || association.id.toString() !== id)) {
			api<TAssociation>(`/associations/${id}`).then((res) => {
				if (res.status === 200 && res.data !== null && res.data !== undefined) {
					if (!equals(res.data, association)) {
						setAssociation(res.data);
					}
				} else if (res.status === 404 || res.status === 400) {
					navigate("/not-found", { replace: true });
				}
			});
		}
	}, [
		id,
		setAssociation,
		association,
		isAssociationIdValid,
		navigate,
	]);

	const filter = id === undefined ? "" : `id_association=eq:${id}`;

	if (!isAssociationIdValid) {
		return null;
	}

	return (
		<Card>
			{ (!id || Number(id)===user?.association.id) && <Link className="ui-trigger px-4 py-3 inline-flex mb-4 text-teal font-semibold" to="/season">Membres · Saison</Link> }
			<List
				line={(u: TUser) => [
					<Cell>{ u.email }</Cell>,
					<Cell><Link className={"record-link"} to={`/users/${u.id}`}>{ u.username }</Link></Cell>,
					<Cell>{ EUserScopeToString(u.scope) }</Cell>,
					<Cell>{ EUserStatusToString(u.status) }</Cell>,
					<Cell>{ u.last_login ? new Date(u.last_login).toLocaleString("fr-FR") : "Jamais" }</Cell>,
					<Cell><Link to={`/associations/${u.association.id}`}>{ u.association.name }</Link></Cell>,
				]}
				columns={[
					{
						name: "Mail",
						id: "email",
						width: "",
					},
					{
						name: "Pseudo",
						id: "username",
					},
					{
						name: "Rôle",
						id: "scope",
					},
					{
						name: "Statut",
						id: "status",
					},
					{
						name: "Dernière connexion",
						id: "last_login",
					},
					{
						name: "Association",
						id: "associations",
					},
				]}
				baseUrl={"/users"} filter={filter}
			/>
		</Card>
	);
}
