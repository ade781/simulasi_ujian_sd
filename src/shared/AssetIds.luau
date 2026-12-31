--!strict

-- Daftar Asset ID Roblox (rbxassetid://...) untuk gambar diagram, Aksara Jawa,
-- sampul buku, mading, karya siswa, poster ruangan, spanduk, tekstur, audio, dan mesh.
-- Nilai "" berarti aset belum diunggah (kode pemanggil wajib punya fallback aman).
local AssetIds = {
	Audio = table.freeze({
		bell_start = "rbxassetid://9113812319", -- Class Bell Long Bursts (ProSoundEffects, 22.5s)
		bell_end = "rbxassetid://9113812319", -- Class Bell Long Bursts (ProSoundEffects)
		morning_birds = "rbxassetid://9112831284", -- Morning Birds 1 (ProSoundEffects, 36s loop)
		village_ambience = "rbxassetid://9112835068", -- Neighborhood Birds 2 (ProSoundEffects, 64.4s loop)
		classroom_fan = "",
		ui_click = "rbxassetid://88442833509532", -- ui-simple-button-click
		pencil_tick = "",
		submit_success = "rbxassetid://112288167822888", -- 1Up - K
		motorcycle_pass = "",
		landmark_ping = "rbxassetid://110217765141398", -- NOTIFICATION
		bedug_soft = "",
		-- Musik orkestra seremonial resmi APMOfficial ("Heroes Of Discovery") sebagai fallback upacara.
		-- Pengguna dapat mengganti dengan rekaman Indonesia Raya berlisensi milik sendiri kapan saja.
		flag_anthem = "rbxassetid://1845360774",
		scout_whistle = "rbxassetid://9118113825", -- Referee Whistle 2 (ProSoundEffects, 1.9s)
		ceremony_march = "rbxassetid://1840205857", -- Snare Drum - Marches (a) (APMOfficial)
		ceremony_solemn = "rbxassetid://1842338137", -- World Affairs (APMOfficial, 13s brass/strings)
		ceremony_applause = "rbxassetid://9112766176", -- Crowd Cheer And Applause 1 (ProSoundEffects)
		construction_ambience = "",
	}) :: { [string]: string },

	Images = table.freeze({
		-- Aksara Jawa nglegena (20 huruf dasar: ha na ca ra ka ... nga)
		aksara_ha = "rbxassetid://80929994378723",
		aksara_na = "rbxassetid://83504852357436",
		aksara_ca = "rbxassetid://113252172536945",
		aksara_ra = "rbxassetid://124906668068209",
		aksara_ka = "rbxassetid://91271600686329",
		aksara_da = "rbxassetid://111848698986944",
		aksara_ta = "rbxassetid://100387494446474",
		aksara_sa = "rbxassetid://86165094452199",
		aksara_wa = "rbxassetid://111176460733439",
		aksara_la = "rbxassetid://128534406172906",
		aksara_pa = "rbxassetid://114400505267656",
		aksara_dha = "rbxassetid://114859889133592",
		aksara_ja = "rbxassetid://140447131734091",
		aksara_ya = "rbxassetid://123747560963322",
		aksara_nya = "rbxassetid://100537295923021",
		aksara_ma = "rbxassetid://123102993691564",
		aksara_ga = "rbxassetid://73221358890017",
		aksara_ba = "rbxassetid://113446534899559",
		aksara_tha = "rbxassetid://86946856664389",
		aksara_nga = "rbxassetid://80589385227114",

		-- Diagram Matematika (dipakai fallback/ilustrasi tambahan)
		math_fraction_half = "rbxassetid://130739228667377",
		math_fraction_quarter = "rbxassetid://87176865557782",
		math_fraction_three_quarters = "rbxassetid://127031020878003",
		math_angle_right = "rbxassetid://95537640975708",
		math_clock_0730 = "rbxassetid://78025437834493",
		math_triangle_area = "rbxassetid://80461919681760",
		math_rectangle_perimeter = "rbxassetid://113615041223760",

		-- Diagram IPAS & Denah Sekolah
		ipas_compass_directions = "rbxassetid://74669844344731",
		ipas_food_chain = "rbxassetid://83405978392211",
		ipas_water_cycle = "rbxassetid://136407309893801",
		map_sdn_cimpon_denah = "rbxassetid://79101652019524",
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
		mading_kelas_1 = "rbxassetid://109800271176623",
		mading_kelas_2 = "rbxassetid://137474107374128",
		mading_kelas_3 = "rbxassetid://80219521967561",
		mading_kelas_4 = "rbxassetid://101144634865125",
		mading_kelas_5 = "rbxassetid://77242810563894",
		mading_kelas_6 = "rbxassetid://119121177300536",
		mading_perpus = "rbxassetid://137997605267710",
	}) :: { [string]: string },

	BookCovers = table.freeze({
		cover_timun_mas = "rbxassetid://129789272309751",
		cover_prambanan = "rbxassetid://127254463309767",
		cover_ki_hajar = "rbxassetid://108321377691958",
		cover_lutung = "rbxassetid://91575763706063",
		cover_beringin = "rbxassetid://98818023651764",
		cover_pramuka = "rbxassetid://140000732457031",
		cover_hewan_endemik = "rbxassetid://120000267008579",
		cover_samudra = "rbxassetid://90625485528010",
		cover_rawa_pening = "rbxassetid://138020594358159",
		cover_kancil_opak = "rbxassetid://134610946936299",
		cover_parangtritis = "rbxassetid://76955163876346",
		cover_diponegoro = "rbxassetid://92677947893711",
		cover_rara_cimpon = "rbxassetid://137732393411650",
		cover_proses_hujan = "rbxassetid://140423324640996",
		cover_tata_surya = "rbxassetid://121707696441191",
		cover_kelas_3_bersih = "rbxassetid://106736127512445",
		cover_biji_mangga = "rbxassetid://124630930383410",
		cover_unggah_ungguh = "rbxassetid://72391728449879",
		cover_gizi_seimbang = "rbxassetid://89670174276650",
		cover_batik_parang = "rbxassetid://130610110783214",
		cover_membaca_menulis = "rbxassetid://81629568801285",
		cover_kamus_inggris = "rbxassetid://93545689444654",
		cover_pancasila = "rbxassetid://106656655209092",
		cover_hak_kewajiban = "rbxassetid://118340571020916",
		cover_aksara_jawa = "rbxassetid://88070855908973",
		cover_wudhu_sholat = "rbxassetid://126162553605948",
		cover_seni_gamelan = "rbxassetid://96534678129433",
		cover_olahraga_pjok = "rbxassetid://133004432158002",
		cover_perkalian = "rbxassetid://120021882558931",
		cover_pecahan = "rbxassetid://126358115242363",
		cover_energi_magnet = "rbxassetid://135487015910213",
		cover_tubuh_kita = "rbxassetid://94953821947016",
	}) :: { [string]: string },

	LibrarySigns = table.freeze({
		rak_cerita_rakyat_fabel = "rbxassetid://102083178445291",
		rak_sains_ensiklopedia = "rbxassetid://115116699737567",
		rak_buku_pelajaran_sd = "rbxassetid://102732610866929",
		rak_bahasa_jawa_budaya = "rbxassetid://122391533648982",
		banner_perpustakaan_tunas_ilmu = "rbxassetid://81672552719592",
	}) :: { [string]: string },

	KaryaSiswa = table.freeze({
		karya_k1_apel = "rbxassetid://98300961925965",
		karya_k1_kucing = "rbxassetid://120844775747188",
		karya_k1_rumah = "rbxassetid://137593272909202",
		karya_k1_matahari = "rbxassetid://120467571865600",
		karya_k1_pohon = "rbxassetid://138259968015552",
		karya_k1_bunga = "rbxassetid://85851444834501",
		karya_k2_origami_kapal = "rbxassetid://125587197612486",
		karya_k2_kelinci = "rbxassetid://97660534948823",
		karya_k2_pelangi = "rbxassetid://105174579097893",
		karya_k3_daun = "rbxassetid://129768005917007",
		karya_k3_bunga_sepatu = "rbxassetid://83938064310164",
		karya_k3_pantai_parangtritis = "rbxassetid://91025529490956",
		karya_k4_batik_parang = "rbxassetid://134716998945012",
		karya_k4_kupu_kupu = "rbxassetid://133761489864713",
		karya_k4_rumah_joglo = "rbxassetid://115853762591791",
		karya_k4_magnet = "rbxassetid://100720319607085",
		karya_k4_panel_surya = "rbxassetid://118491027682846",
		karya_k3_akar_tanaman = "rbxassetid://125597749044024",
		karya_k5_siklus_air = "rbxassetid://83665552529625",
		karya_k5_diponegoro = "rbxassetid://82857632079976",
		karya_k5_rantai_makanan = "rbxassetid://94703231333479",
		karya_k6_tata_surya = "rbxassetid://96048162482505",
		karya_k6_batik_kawung = "rbxassetid://93579304922231",
		karya_k6_rangkaian_listrik = "rbxassetid://128450678725288",
		karya_k6_bangun_ruang = "rbxassetid://126524627088981",
		karya_k5_peta_indonesia = "rbxassetid://78115937013562",
		karya_k6_ornamen_kaligrafi = "rbxassetid://114951199303733",
	}) :: { [string]: string },

	PostersKelas = table.freeze({
		poster_k1_huruf_az = "rbxassetid://87704414990441",
		poster_k1_angka_1_20 = "rbxassetid://119506617952108",
		poster_k1_hari_bulan = "rbxassetid://83212977272007",
		poster_k2_bangun_datar = "rbxassetid://114050885315724",
		poster_k3_tabel_perkalian = "rbxassetid://116334444384530",
		poster_k3_arah_mata_angin = "rbxassetid://128532571362813",
		poster_k4_pecahan_sudut = "rbxassetid://123464591299774",
		poster_k4_daur_hidup = "rbxassetid://98192679758123",
		poster_k5_sistem_pencernaan = "rbxassetid://132952925345689",
		poster_k5_rantai_makanan = "rbxassetid://84432493233570",
		poster_k5_peta_indonesia = "rbxassetid://133081498143681",
		poster_k6_tata_surya = "rbxassetid://120980059343180",
		poster_k6_aksara_jawa = "rbxassetid://130170314312390",
		poster_k6_rumus_luas_volume = "rbxassetid://70902697915262",
		poster_pancasila = "rbxassetid://89434778404356",
		poster_k6_target_tka_2026 = "rbxassetid://72624143707772",
	}) :: { [string]: string },

	PostersRuangan = table.freeze({
		poster_mushola_bismillah = "rbxassetid://125768664918541",
		poster_mushola_tata_wudhu = "rbxassetid://88865842773372",
		poster_mushola_tata_sholat = "rbxassetid://80824592797590",
		poster_mushola_doa_belajar = "rbxassetid://122332321701149",
		poster_uks_cuci_tangan = "rbxassetid://136888035896284",
		poster_uks_isi_piringku = "rbxassetid://119799077461962",
		poster_uks_kotak_p3k = "rbxassetid://83261271347723",
		poster_uks_kebersihan_gigi = "rbxassetid://76649975762092",
		poster_kantin_menu_sehat = "rbxassetid://129992099701775",
		poster_dapur_pangan_aman = "rbxassetid://94185173527620",
		poster_kantin_pilah_sampah = "rbxassetid://77135014979355",
		poster_hemat_air_listrik = "rbxassetid://137145202476123",
		poster_guru_visi_misi = "rbxassetid://103634137237839",
		poster_guru_struktur_organisasi = "rbxassetid://101908286097416",
		poster_pjok_pemanasan = "rbxassetid://71734685738753",
		poster_lab_keselamatan_ipa = "rbxassetid://85472507909175",
		poster_budaya_rumah_joglo = "rbxassetid://114218295311572",
		poster_budaya_batik_parang = "rbxassetid://126565199379406",
		poster_budaya_batik_kawung = "rbxassetid://139066239635472",
		poster_budaya_gamelan_jawa = "rbxassetid://123447321340807",
	}) :: { [string]: string },

	BannersDanPapan = table.freeze({
		mural_made_by_ade7 = "rbxassetid://127466251046934",
		spanduk_selamat_datang = "rbxassetid://78040610660147",
		spanduk_sekolah_ramah_anak = "rbxassetid://115402715925191",
		papan_toko_mbak_sati = "rbxassetid://129160895243319",
		papan_nana_pancing = "rbxassetid://81339137531973",
		papan_warung_pojok = "rbxassetid://118737580685681",
		papan_suro_garage = "rbxassetid://103934499251888",
		papan_bengkel_las = "rbxassetid://139429288241666",
		papan_pos_ronda = "rbxassetid://133742279869935",
		papan_batas_dusun = "rbxassetid://95893662832516",
		rambu_kawasan_sekolah = "rbxassetid://115333940931056",
	}) :: { [string]: string },

	BannersDanPapanV6 = table.freeze({
		papan_proyek_toko_sati = "",
		papan_masjid_darussalam = "",
		papan_mie_ayam_merapi = "",
		papan_toko_putra_cell = "",
		rambu_jl_samas_kretek = "",
	}) :: { [string]: string },

	IlustrasiBuku = table.freeze({
		ilus_cerita_rawa_pening = "rbxassetid://70429483263072",
		ilus_cerita_kancil_buaya = "rbxassetid://114856863462178",
		ilus_cerita_timun_mas = "rbxassetid://83899478035126",
		ilus_cerita_prambanan = "rbxassetid://102786320785976",
		ilus_cerita_lutung_kasarung = "rbxassetid://116859169353831",
		ilus_cerita_diponegoro = "rbxassetid://118232802763922",
		ilus_cerita_ki_hajar = "rbxassetid://124109077577835",
		ilus_cerita_parangtritis = "rbxassetid://90563569620900",
		ilus_cerita_sawah_cimpon = "rbxassetid://76038916269769",
		ilus_mapel_pecahan_pizza = "rbxassetid://97078775444292",
		ilus_mapel_jam_0730 = "rbxassetid://101566296050451",
		ilus_mapel_bangun_datar = "rbxassetid://107336813063639",
		ilus_mapel_siklus_air = "rbxassetid://129033574906552",
		ilus_mapel_tata_surya = "rbxassetid://118942253078967",
		ilus_mapel_magnet = "rbxassetid://89059289619430",
		ilus_mapel_rangkaian_listrik = "rbxassetid://75388190499652",
		ilus_mapel_pencernaan = "rbxassetid://84584184121007",
		ilus_mapel_hewan_endemik = "rbxassetid://112186890421536",
	}) :: { [string]: string },

	TexturesSeamless = table.freeze({
		tex_keramik_kelas_krem = "rbxassetid://98462468079904",
		tex_paving_halaman = "rbxassetid://108045820130197",
		tex_aspal_jalan_desa = "rbxassetid://86607800637172",
		tex_lantai_kayu_jati = "rbxassetid://117792412874585",
		tex_genteng_terracotta = "rbxassetid://117159542649655",
		tex_dinding_mint_sekolah = "rbxassetid://133170133221708",
		tex_bata_merah_desa = "rbxassetid://133620498027962",
		tex_anyaman_bambu_gedek = "rbxassetid://100945576197409",
		tex_sawah_padi_hijau = "rbxassetid://113240530705313",
		tex_rumput_halaman = "rbxassetid://98613996051903",
		tex_tanah_kebun_cokelat = "rbxassetid://96550141746757",
		tex_semak_daun_tropis = "rbxassetid://102820738100248",
	}) :: { [string]: string },

	Props2D = table.freeze({
		prop_jam_dinding_0700 = "rbxassetid://77162757933104",
		prop_kalender_dinding = "rbxassetid://128475427654202",
		prop_papan_tulis_semangat = "rbxassetid://92604600719471",
		prop_pelat_motor_ab2026sd = "rbxassetid://76427557584138",
	}) :: { [string]: string },
}

return table.freeze(AssetIds)
