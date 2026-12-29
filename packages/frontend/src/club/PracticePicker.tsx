import { useState } from "preact/hooks";
import {
	Activity, activities, activityOf, chooseSection, practices, Sections,
} from "./activities";
import { useUser } from "../user/useUser";
import { useApi } from "../utils/useApi";
import { Field } from "./shared";

export function useSections(enabled = true, tick = 0) {
	const { user } = useUser();
	// Key the response to the session. A change of club must never reuse another club's sections.
	return useApi<Sections>(`/sections?context=${user?.association.id}-${user?.id}`, [tick], {
		if: !!user && enabled,
		parseDates: false,
	});
}

export function PracticePicker({
	value, onSelect, choices = activities,
}: {
	value: Activity;
	onSelect: (activity: Activity) => void;
	choices?: Activity[];
}) {
	const cycling = choices.filter(a => a !== "moto");
	const [last, remember] = useState<Activity>(value);
	return (
		<div className="hb-list">
			<div className="hb-row">
				<strong>Pratique</strong>
				<div className="hb-tabs" role="group" aria-label="Pratique">
					{ choices.includes("moto") &&
						<button
							type="button" aria-pressed={value === "moto"} onClick={() => {
								if (value !== "moto") { remember(value); }
								onSelect("moto");
							}}
						>Moto
						</button> }
					{ cycling.length > 0 &&
						<button
							type="button" aria-pressed={value !== "moto"} onClick={() => {
								if (value === "moto") { onSelect(cycling.find(a => a === last) ?? cycling[0]); }
							}}
						>Vélo
						</button> }
				</div>
			</div>
			{ value !== "moto" &&
				<Field name="Discipline">
					<select value={value} onChange={e => onSelect(activityOf(e.currentTarget.value))}>
						{ cycling.map(a => <option key={a} value={a}>{ practices[a] }</option>) }
					</select>
				</Field> }
		</div>
	);
}

export function EventPractice({
	club, activity, sectionId, onChange,
}: {
	club?: number;
	activity: Activity;
	sectionId: number;
	onChange: (selection: {
		activity: Activity;
		sectionId: number
	}) => void;
}) {
	const { user } = useUser();
	const own = !club || club === user?.association.id;
	const { data } = useSections(own);
	const sections = data?.sections ?? [];
	const selected = sections.find(s => s.id === sectionId);
	return (
		<div className="hb-stack sm:col-span-2 hb-item">
			{ own && sections.length > 0 &&
				<Field name="Section du club">
					<select value={sectionId} onChange={e => onChange(chooseSection(sections, +e.currentTarget.value, activity))}>
						<option value="0">Sans section</option>
						{ sections.map(s => <option key={s.id} value={s.id}>{ s.name }</option>) }
					</select>
				</Field> }
			<PracticePicker
				value={activity} choices={selected?.activities} onSelect={value => onChange({
					activity: value,
					sectionId,
				})}
			/>
			<small>Pratique par défaut des nouvelles étapes. Chacun choisit sa monture.</small>
			{ selected?.equipment && <p>Matériel conseillé · { selected.equipment }</p> }
			{ selected?.vocabulary && <p>Vocabulaire · { selected.vocabulary }</p> }
		</div>
	);
}
