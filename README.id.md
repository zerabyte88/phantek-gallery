<div align="center">
  <img src="assets/app_icon_readme.png" alt="Phantek Gallery" width="120" />

  # Phantek Gallery

  **Galeri Android offline untuk foto, video, file PSD, dan manga, lengkap dengan OCR lokal di perangkat serta terjemahan dialog via API OpenAI-compatible.**

  [![Version](https://img.shields.io/badge/Version-v2.22.0-3b82f6.svg?style=flat-square)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![Platform](https://img.shields.io/badge/Platform-Android%208.0%2B-10b981.svg?style=flat-square&logo=android&logoColor=white)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![Architecture](https://img.shields.io/badge/Arch-arm64--v8a-8b5cf6.svg?style=flat-square&logo=arm&logoColor=white)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![Engine](https://img.shields.io/badge/Engine-Flutter%20%7C%20OpenAI--Compatible-6366f1.svg?style=flat-square)](https://github.com/zerabyte88/phantek-gallery/releases)
  [![License](https://img.shields.io/badge/License-MIT-f59e0b.svg?style=flat-square&logo=open-source-initiative&logoColor=white)](LICENSE)

  [Unduh APK](https://github.com/zerabyte88/phantek-gallery/releases/latest) • [Fitur](#fitur) • [Pengaturan Terjemahan](#pengaturan-terjemahan) • [Format yang Didukung](#format-yang-didukung) • [Teknologi](#teknologi) • [Izin](#izin) • [Build](#build-dari-source) • [Lisensi](#lisensi)

  [English](README.md) | **Bahasa Indonesia**
</div>

---

## Ringkasan

Phantek Gallery adalah aplikasi galeri Android offline-first untuk foto, video, file Adobe Photoshop (`.psd`), dan manga. Semua media Anda tetap berada di perangkat tanpa pelacakan, tanpa iklan, dan tanpa akun cloud wajib.

Untuk pembaca komik dan manga, Phantek Gallery memadukan OCR lokal di perangkat (**Google ML Kit Text Recognition**) dengan **API OpenAI-compatible** apa pun (server AI lokal mana saja lewat LAN, maupun endpoint OpenAI-compatible jarak jauh) agar terjemahan dialog terasa natural tanpa membebani suhu dan RAM HP.

---

## Fitur

### Galeri & Penampil

- **Startup Cepat & Pipeline Thumbnail Koleksi Besar**: Pemindaian MediaStore massal native Android, cache JSON di background isolate, indeks disk cache non-blocking, prioritas antrean thumbnail dari atas layar (dengan peningkatan resolusi ditunda saat thumbnail awal dimuat), serta pengelompokan album secara lazy.
- **Grid Responsif & Pinch-to-Zoom Kontinu**: Pilih kepadatan **3, 4, 6, atau 8 kolom** lewat Pengaturan, atau zoom secara mulus di semua tab (Semua, Foto, Video, Album) maupun di dalam folder album (termasuk pada area kosong di album berisi sedikit media) menggunakan gesture cubit 2 jari dengan 2-layer crossfade dan skala 1:1 mengikuti jari, perpindahan multi-level terus-menerus saat jari ditahan, snap otomatis saat jari dilepas, sinkronisasi posisi scroll, efek pantulan kecil saat mentok batas, cache thumbnail bebas lag, dan penguncian scroll otomatis.
- **Navigasi & Seleksi Cepat**: Perpindahan tab instan antara tampilan grid dan album, timeline terkelompok berdasarkan tanggal, gagang fast-scroll di tepi kanan dengan indikator Bulan/Tahun, pencarian buram (frosted-blur) di grid dan album, serta seleksi tahan-dan-geser (drag-to-select).
- **Thumbnail Hi-Res Otomatis Saat Diam**: Secara otomatis mempertajam thumbnail foto, video, dan PSD yang terlihat di layar saat guliran berhenti sehingga teks kecil dan detail mudah terbaca tanpa membuka item, lalu melepaskan bitmap hi-res saat guliran dilanjutkan.
- **Penampil Layer PSD**: Buka file Adobe Photoshop (`.psd`) dengan pratinjau JPEG tertanam serta panel khusus untuk menyalakan atau mematikan visibilitas tiap layer.
- **Video Akselerasi Hardware & Zoom Layar Penuh**: Dibangun di atas AndroidX Media3 / ExoPlayer dengan ketuk ganda untuk lompat durasi, gesture kecerahan dan volume, pratinjau frame seekbar, lanjutkan pemutaran terakhir, serta zoom cubit dan ketuk ganda layar penuh untuk foto maupun video.
- **Inspektor EXIF & Info Teknis**: Panel ringkas 2 kolom yang menampilkan data EXIF kamera (model, bukaan, kecepatan rana, ISO, panjang fokus), metadata karya seni (format, ruang warna, DPI cetak, perangkat lunak pembuat, jumlah layer PSD), serta detail video/audio (bitrate, FPS, codec, kanal, sample rate), dengan otomatis menyembunyikan bidang yang kosong.

### Pembaca Manga & Terjemahan

- **Terjemahan API OpenAI-Compatible**: Hubungkan ke server AI lokal pribadi mana pun lewat Wi-Fi/LAN (misalnya LM Studio, Ollama, llama.cpp, vLLM, KoboldCpp, LocalAI, Jan, dan lainnya) atau endpoint API OpenAI-compatible jarak jauh apa pun (termasuk path kustom di luar `/v1`).
- **Gaya Overlay & Ukuran Teks yang Bisa Diatur**: Pilih antara gaya balon *Google Lens*, *Manga Klasik*, *Kontras Gelap*, dan *Transparan* beserta pengatur skala font lengkap dengan pratinjau JP ke EN di Pengaturan.
- **Geometri Balon Dialog Natural**:
  - **Kontur Balon Asli Terjaga**: Balon dialog mempertahankan batas aslinya tanpa menggelembung berlebihan atau menutupi gambar karakter.
  - **Alur Dialog Vertikal**: Memutar terjemahan bahasa Inggris secara otomatis untuk balon vertikal yang sempit (90 derajat searah jarum jam dengan urutan kolom kanan-ke-kiri) agar tetap rapi dibaca.
- **Pembaca Manga dengan Natural Sort & Lompat Halaman**: Mode baca vertikal tanpa jeda dengan tata letak penuh, indikator progres chapter, bilah lompat halaman di bawah (slider scrubber, tombol sebelum/sesudah, dan input nomor halaman langsung), serta pengurutan alfanumerik natural (`Chapter 1`, `1.1`, `2.1`, `10`).

### Privasi & Keamanan

- **Lokal & Privat**: Tanpa analitik dan tanpa pelacakan. Penjelajahan galeri dan OCR berjalan 100% di perangkat; permintaan terjemahan hanya dikirim ke endpoint OpenAI-compatible yang Anda atur sendiri, dan API key yang disimpan dienkripsi melalui **Android Keystore (AES-256-GCM)**.
- **Kunci Aplikasi Biometrik**: Layar kunci sidik jari, pengenalan wajah, atau PIN perangkat dengan waktu kunci otomatis yang dapat diatur (*Langsung*, *30d*, *1m*, *5m*).
- **Perlindungan Layar**: Opsi Android `FLAG_SECURE` untuk memblokir tangkapan layar, perekaman layar, dan pratinjau di recent apps.
- **Tempat Sampah (Recycle Bin)**: Folder `.trash` sementara dengan jadwal pembersihan otomatis (7, 14, 30 hari, atau tidak pernah), seleksi geser, serta pop-up konfirmasi untuk aksi pulihkan (restore) maupun hapus permanen.

### Personalisasi

- **Tema Visual & Nama Aplikasi**: *Mode Gelap*, *Mode Terang*, *Sunlight*, *Snowfall*, *Midnight*, dan *Sakura* dengan header tema dinamis yang berhenti otomatis saat tertutup atau di latar belakang, ditambah pilihan **Nama Aplikasi** (`Phantek Gallery`, `Gallery`, `Albums`) di **Pengaturan > Tampilan** agar menyatu dengan aplikasi lain.
- **Kustomisasi Warna Tema & Kontras Tinggi**: Pilih warna aksen kustom dari 12 preset warna atau slider hue pelangi, serta aktifkan mode **Kontras Tinggi** untuk border yang lebih tajam dan keterbacaan teks yang lebih baik di tema gelap maupun terang.
- **22 Bahasa**: Diurutkan A-Z berdasarkan nama asli bahasa.

---

## Pengaturan Terjemahan

Phantek Gallery menggunakan protokol REST OpenAI-compatible standar (`GET /models` untuk tes koneksi dan `POST /chat/completions` dengan header opsional `Authorization: Bearer <key>`).

### Opsi 1: Server AI Lokal (Semua Server OpenAI-Compatible)

Mendukung semua server inferensi lokal yang menyediakan API OpenAI-compatible, seperti LM Studio, Ollama, llama.cpp (`llama-server`), vLLM, KoboldCpp, LocalAI, Jan, dan sebagainya.

1. **Jalankan Server di PC**:
   - Jalankan server AI lokal pilihan Anda lalu muat model terjemahan (misal `Qwen/Qwen2.5-7B-Instruct`).
   - Aktifkan akses jaringan/LAN pada server, lalu catat port-nya (misal `1234`, `11434`, `8080`) dan alamat IP LAN PC Anda (misal `http://192.168.1.100:1234`).
   - *(Opsional)* Izinkan koneksi masuk pada port tersebut di firewall PC Anda.
2. **Atur di Phantek Gallery**:
   - Buka **Pengaturan > Terjemahan Manga > Konfigurasi API OpenAI-Compatible**.
   - Masukkan **URL Base API** (misal `http://192.168.1.100:1234` atau `http://10.0.2.2:1234` untuk Android Emulator). URL tanpa path akan otomatis ditambahkan `/v1`.
   - Ketuk **Tes Koneksi** untuk memastikan koneksi berhasil lalu pilih model yang tersedia.

### Opsi 2: API OpenAI-Compatible Jarak Jauh

1. Buka **Pengaturan > Terjemahan Manga > Konfigurasi API OpenAI-Compatible**.
2. Masukkan **URL Base API** dari penyedia pilihan Anda, misalnya:
   - `https://api.openai.com/v1`
   - `https://openrouter.ai/api/v1`
   - `https://api.groq.com/openai/v1`
   - Path kustom non-`/v1` (misal `https://generativelanguage.googleapis.com/v1beta/openai` atau `https://open.bigmodel.cn/api/paas/v4`) dipertahankan apa adanya, dan akhiran `/chat/completions` akan otomatis dipotong jika ikut ditempel.
3. Masukkan **API Key** serta **Nama Model**, lalu ketuk **Tes Koneksi** dan **Simpan**.

---

## Format yang Didukung

<div align="center">

| Tipe | Ekstensi | Codec / Detail | Catatan |
| :---: | :---: | :---: | :--- |
| **Foto** | `.jpg`, `.jpeg`, `.png`, `.webp`, `.heic`, `.bmp` | Decoder gambar standar | Ekstraksi EXIF dan cache downsampled |
| **Animasi** | `.gif` | Decoder multi-frame | Pemutaran frame demi frame |
| **Desain** | `.psd` | Adobe Photoshop Document | Pratinjau JPEG tertanam dan toggle tiap layer |
| **Video** | `.mp4`, `.mkv`, `.mov`, `.webm` | H.264, H.265 (HEVC), VP9, AV1 | Akselerasi hardware via AndroidX Media3 / ExoPlayer |

</div>

---

## Teknologi

<div align="center">

| Lapisan | Paket / Alat | Peran |
| :---: | :---: | :--- |
| **Framework** | Flutter (Dart SDK `^3.5`) | Rendering UI, animasi, gesture, dan lokalisasi |
| **Manajemen State** | `flutter_riverpod` (`^2.5.1`) | State reaktif dan dependency injection |
| **Pemutar Video** | `video_player` (`^2.9.2`) | Pemutaran video hardware via AndroidX Media3 / ExoPlayer |
| **API Terjemahan** | Klien REST OpenAI-compatible | Lokalisasi dialog manga via server AI lokal maupun endpoint jarak jauh |
| **OCR di Perangkat** | `google_mlkit_text_recognition` (`^1.0.1`) | Pengenalan aksara offline (Jepang, Mandarin, Korea, Latin) |
| **Pemindaian Media** | `photo_manager`, `permission_handler` | Kueri media scoped storage dan pengelolaan izin |
| **Jembatan Native** | Kotlin MethodChannels | `FLAG_SECURE`, pemindai massal MediaStore & pemuat thumbnail, FileProvider |
| **Penyimpanan & Cache** | `shared_preferences`, `path_provider` | Penyimpanan pengaturan dan disk cache thumbnail |

</div>

---

## Izin

<div align="center">

| Izin | Tujuan |
| :--- | :--- |
| `READ_MEDIA_IMAGES` / `READ_MEDIA_VIDEO` | Mengakses foto dan video pada Android 13+ (API 33+) |
| `READ_MEDIA_VISUAL_USER_SELECTED` | Akses media parsial pilihan pengguna pada Android 14+ (API 34+) |
| `READ_EXTERNAL_STORAGE` / `WRITE_EXTERNAL_STORAGE` | Akses penyimpanan pada Android 12 ke bawah |
| `MANAGE_EXTERNAL_STORAGE` | Pengelolaan file langsung untuk tempat sampah `.trash` dan operasi file |
| `ACCESS_MEDIA_LOCATION` | Membaca metadata lokasi dari foto kamera |

</div>

---

## Build dari Source

### Prasyarat

- Flutter SDK `^3.5`
- Android SDK dan Java 17+

### Langkah

```bash
# Clone repositori
git clone https://github.com/zerabyte88/phantek-gallery.git
cd phantek-gallery

# Pasang dependensi
flutter pub get

# Jalankan unit & widget test
flutter test

# Build release APK 64-bit
flutter build apk --release --target-platform android-arm64
```

File APK hasil build (`arm64-v8a`) tersimpan di `build/app/outputs/flutter-apk/app-release.apk`.

---

## Lisensi

Proyek ini adalah perangkat lunak open-source yang dirilis di bawah **[Lisensi MIT](LICENSE)**.

Komponen pihak ketiga (AndroidX Media3, Flutter, dan plugin bawaan) tunduk pada lisensi open-source masing-masing (Apache 2.0, BSD, MIT), yang dapat dilihat di dalam aplikasi melalui **Pengaturan > Tentang > Lisensi**.
