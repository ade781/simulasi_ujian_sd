--!strict

-- Daftar Asset ID Roblox (rbxassetid://...) untuk gambar diagram, Aksara Jawa,
-- audio ambient sekolah, dan mesh prop setelah diunggah lewat Asset Manager.
-- Nilai "" berarti aset belum diunggah (kode pemanggil wajib punya fallback aman).
local AssetIds = {
	Audio = table.freeze({
		bell_start = "",
		bell_end = "",
		morning_birds = "",
		village_ambience = "",
		classroom_fan = "",
		ui_click = "",
		pencil_tick = "",
		submit_success = "",
		motorcycle_pass = "",
	}) :: { [string]: string },

	Images = table.freeze({
		-- Aksara Jawa nglegena (20 huruf dasar: ha na ca ra ka ... nga)
		aksara_ha = "",
		aksara_na = "",
		aksara_ca = "",
		aksara_ra = "",
		aksara_ka = "",
		aksara_da = "",
		aksara_ta = "",
		aksara_sa = "",
		aksara_wa = "",
		aksara_la = "",
		aksara_pa = "",
		aksara_dha = "",
		aksara_ja = "",
		aksara_ya = "",
		aksara_nya = "",
		aksara_ma = "",
		aksara_ga = "",
		aksara_ba = "",
		aksara_tha = "",
		aksara_nga = "",

		-- Diagram Matematika
		math_fraction_half = "",
		math_fraction_quarter = "",
		math_fraction_three_quarters = "",
		math_angle_right = "",
		math_clock_0730 = "",
		math_triangle_area = "",
		math_rectangle_perimeter = "",

		-- Diagram IPAS & Denah Sekolah
		ipas_compass_directions = "",
		ipas_food_chain = "",
		ipas_water_cycle = "",
		map_sdn_cimpon_denah = "",
	}) :: { [string]: string },

	Models = table.freeze({
		meja_kursi_sd = "",
		tiang_bendera = "",
		gerobak_warung = "",
		pohon_glodokan = "",
		pohon_pisang = "",
		motor_parkir = "",
	}) :: { [string]: string },

	Mading = table.freeze({
		mading_kelas_1 = "",
		mading_kelas_2 = "",
		mading_kelas_3 = "",
		mading_kelas_4 = "",
		mading_kelas_5 = "",
		mading_kelas_6 = "",
		mading_perpus = "",
	}) :: { [string]: string },

	BookCovers = table.freeze({
		cover_rawa_pening = "",
		cover_kancil_opak = "",
		cover_parangtritis = "",
		cover_diponegoro = "",
		cover_rara_cimpon = "",
		cover_proses_hujan = "",
		cover_tata_surya = "",
		cover_kelas_3_bersih = "",
		cover_biji_mangga = "",
		cover_unggah_ungguh = "",
		cover_gizi_seimbang = "",
		cover_batik_parang = "",
	}) :: { [string]: string },
}

return table.freeze(AssetIds)
