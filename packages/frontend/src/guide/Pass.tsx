// The same alpine skyline marks the guide in both themes.
export function Pass() {
	return (
		<svg className="guide-pass" aria-hidden="true" viewBox="0 0 640 280" fill="none" preserveAspectRatio="xMaxYMid slice">
			<defs>
				<linearGradient id="pass-sky" x2="0.22" y2="1">
					<stop stop-color="#0e5260"/>
					<stop offset=".46" stop-color="#6fbdb2"/>
					<stop offset=".73" stop-color="#ffe2aa"/>
				</linearGradient>
				<linearGradient id="pass-shade">
					<stop stop-color="#10373e"/>
					<stop offset="1" stop-color="#10373e" stop-opacity="0"/>
				</linearGradient>
				<path id="pass-pine" d="M0 0l-7 19 4-2-7 14 6-2-9 16H13L4 29l6 2-7-14 4 2z"/>
			</defs>
			<path fill="url(#pass-sky)" d="M0 0h640v280H0z"/>
			<circle cx="428" cy="111" r="87" fill="#ffd797" opacity=".14"/>
			<circle cx="428" cy="111" r="65" fill="#ffe5aa" opacity=".24"/>
			<circle cx="428" cy="111" r="48" fill="#ffb16e"/>
			<path d="M244 92h79m-36-8h50m138 10h75m-58 7h30M372 123h82" stroke="#fff1cd" opacity=".62" stroke-linecap="round" stroke-width="2"/>
			<path d="M74 165 205 92l46 17 45-36 93 66 40-19 30 9 31-22 64 42 86 31v82H0z" fill="#519594"/>
			<path fill="#286673" d="M0 210 235 58l55 58 26-11 79 48 41-11 70-52 47-49 87 76v121H0z"/>
			<path fill="#9ad1bc" d="m235 58 56 58-19-7 39 36-72-45-24-9-33 11zm197 90 74-58 47-49-33 57-4-10-12 21z"/>
			<path fill="#ffeed2" d="m203 84 32-26 30 32-22-12-5 5-6-11zm307 2 43-45 44 39-35-20-4 9-9-10-13 18 2-11z"/>
			<path fill="#1c505a" d="M0 133 131 68l137 95 120 26 128-58 48 9 76-57v197H0z"/>
			<path fill="#4a8f83" d="M0 221Q203 159 406 175T640 167V280H0z"/>
			<path fill="#103a43" d="M0 160Q169 103 367 198Q546 173 640 131V280H0z"/>
			<path fill="#226462" d="M286 280C292 226 559 229 513 202C474 181 383 196 408 175C344 198 477 195 480 207C485 219 204 208 191 280Z"/>
			<path fill="#08252e" d="M0 247Q210 206 392 244T640 197V280H0z"/>
			<path d="M158 294C199 201 492 234 500 208S359 193 411 174" stroke="#08252e" stroke-width="13"/>
			<path d="M158 294C199 201 492 234 500 208S359 193 411 174" stroke="#6deacd" stroke-width="4" stroke-linecap="round"/>
			<path d="m351 212 24 11-27 6 6-7z" fill="#fff1d2" stroke="#0a3036" stroke-width="2" stroke-linejoin="round"/>
			{ [
				[
					160,
					90,
					2.4,
				],
				[
					204,
					129,
					1.5,
				],
				[
					245,
					139,
					1,
				],
				[
					305,
					154,
					0.7,
				],
				[
					320,
					167,
					0.6,
				],
				[
					334,
					157,
					0.76,
				],
				[
					521,
					144,
					0.94,
				],
				[
					542,
					126,
					1.35,
				],
				[
					560,
					149,
					1.05,
				],
				[
					578,
					90,
					2,
				],
				[
					607,
					56,
					2.8,
				],
				[
					635,
					102,
					2.5,
				],
			].map(([
				x,
				y,
				size,
			]) => <use key={x} href="#pass-pine" fill="#103a43" transform={`translate(${x} ${y}) scale(${size})`}/>) }
			<path d="M411 174v-36" stroke="#fff5e0" stroke-width="3" stroke-linecap="round"/>
			<path d="m412 138 28 8-28 9z" fill="#ff9157"/>
			<circle cx="411" cy="174" r="5" stroke="#fff5e0" fill="#ff9157" stroke-width="2"/>
			<path fill="url(#pass-shade)" d="M0 0h328v280H0z"/>
		</svg>
	);
}
