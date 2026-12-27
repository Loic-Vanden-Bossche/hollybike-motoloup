import {
	useEffect, useState,
} from "preact/hooks";
import { Feedback } from "../club/shared";
import { Select } from "../components/Select/Select";
import { RedStar } from "../components/RedStar/RedStar";
import { EUserScope } from "../types/EUserScope";
import type { TList } from "../types/TList";
import type { TAssociation } from "../types/TAssociation";
import { useUser } from "../user/useUser";
import { useApi } from "../utils/useApi";
import { useConfMode } from "../utils/useConfMode";
import { useReload } from "../utils/useReload";

// Only the cloud API offers a choice of clubs. Otherwise the server uses the caller's club.
export function useTargetAssociation() {
	const { user } = useUser();
	const {
		onPremise, installationStatus, reloadConfMode,
	} = useConfMode();
	const root = user?.scope === EUserScope.Root;
	const [association, select] = useState<number>();
	const [limit, setLimit] = useState(20);
	const {
		reload, doReload,
	} = useReload();
	const {
		data, status,
	} = useApi<TList<TAssociation>>(`/associations?per_page=${limit}`, [reload], { if: root && onPremise === false });

	useEffect(() => {
		if (data && data.total_data > limit) { setLimit(data.total_data); }
	}, [data, limit]);

	if (!root || onPremise) {
		return {
			association: undefined,
			field: null,
			ready: true,
		};
	}
	const options = data?.data.map(club => ({
		value: club.id,
		name: club.name,
	}));
	const field =
		<>
			<p className="text-sm font-medium text-subtext-1">Association <RedStar/></p>
			{ onPremise === undefined ?
				<Feedback status={installationStatus} retry={reloadConfMode}/> :
				options ?
					<Select label="Association" searchable={options.length > 5} options={options} value={association} onChange={v => select(v as number)}/> :
					<Feedback status={status} retry={doReload}/> }
		</>;
	return {
		association,
		ready: !!options?.some(option => option.value === association),
		field,
	};
}
