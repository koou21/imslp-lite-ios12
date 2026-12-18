#import "Localization.h"

NSNotificationName const kIMSLPLanguageDidChangeNotification = @"IMSLPLanguageDidChangeNotification";

NSString *const kIMSLPLangEnglish      = @"en";
NSString *const kIMSLPLangPortugueseBR = @"pt-BR";

static NSString *const kLanguageDefaultsKey = @"IMSLPLite.Language";

@implementation IMSLPLocalization

+ (NSArray<NSString *> *)supportedLanguages {
    return @[kIMSLPLangPortugueseBR, kIMSLPLangEnglish];
}

+ (NSString *)displayNameForLanguage:(NSString *)langCode {
    if ([langCode isEqualToString:kIMSLPLangPortugueseBR]) {
        return @"Português (BR)";
    }
    return @"English";
}

+ (NSString *)defaultSystemLanguage {
    NSString *pref = [NSLocale preferredLanguages].firstObject.lowercaseString ?: @"";
    if ([pref hasPrefix:@"pt"]) {
        return kIMSLPLangPortugueseBR;
    }
    return kIMSLPLangEnglish;
}

+ (NSString *)currentLanguage {
    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kLanguageDefaultsKey];
    if ([saved isEqualToString:kIMSLPLangPortugueseBR] || [saved isEqualToString:kIMSLPLangEnglish]) {
        return saved;
    }
    return [self defaultSystemLanguage];
}

+ (void)setCurrentLanguage:(NSString *)langCode {
    NSString *normalized = [langCode isEqualToString:kIMSLPLangPortugueseBR] ? kIMSLPLangPortugueseBR : kIMSLPLangEnglish;
    NSString *prev = [self currentLanguage];
    [[NSUserDefaults standardUserDefaults] setObject:normalized forKey:kLanguageDefaultsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    if (![prev isEqualToString:normalized]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:kIMSLPLanguageDidChangeNotification object:nil];
    }
}

+ (NSDictionary<NSString *, NSString *> *)tableForLanguage:(NSString *)langCode {
    static NSDictionary<NSString *, NSString *> *ptTable = nil;
    static NSDictionary<NSString *, NSString *> *enTable = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        ptTable = @{
            // Tabs & common
            @"tab_search": @"Buscar",
            @"tab_library": @"Biblioteca",
            @"tab_settings": @"Ajustes",
            @"common_ok": @"OK",
            @"common_cancel": @"Cancelar",
            @"common_done": @"Concluir",
            @"common_go": @"Ir",
            @"common_delete": @"Apagar",
            @"common_scores": @"Partituras",
            @"common_score": @"Partitura",

            // Search
            @"search_placeholder_default": @"Buscar obra ou compositor (ex: Chopin Ballade)...",
            @"search_placeholder_works": @"Buscar obra (ex: Ballade Op.23, Nocturne Chopin)...",
            @"search_placeholder_composers": @"Buscar compositor (ex: Chopin, Bach, Villa-Lobos)...",
            @"search_seg_works": @"Obras",
            @"search_seg_composers": @"Compositores",
            @"search_error": @"Erro na busca.",
            @"search_no_works": @"Nenhuma obra encontrada.\nTente o nome em inglês ou busque na aba Compositores.",
            @"search_no_composers": @"Nenhum compositor encontrado.\nTente o sobrenome (ex: Beethoven, Chopin, Bach).",
            @"search_header_recents": @"Buscas Recentes",
            @"search_header_popular": @"Compositores Populares",
            @"search_header_works_fmt": @"Obras (%lu)",
            @"search_header_composers_fmt": @"Compositores (%lu)",
            @"search_recent_detail": @"Busca recente",
            @"search_view_all_works": @"Ver todas as obras",
            @"search_composer_detail": @"Compositor · tocar para ver obras",

            // Composer works
            @"composer_filter_fmt": @"Filtrar obras de %@...",
            @"composer_load_error": @"Erro ao carregar obras.",
            @"composer_empty_none": @"Nenhuma obra encontrada para este compositor.",
            @"composer_empty_filter": @"Nenhuma obra corresponde ao filtro.",
            @"composer_loading_more": @"Carregando mais obras...",
            @"composer_load_more": @"Carregar mais obras...",

            // Work detail
            @"work_seg_all": @"Todas",
            @"work_seg_originals": @"Originais",
            @"work_seg_arrangements": @"Arranjos",
            @"work_filter_placeholder": @"Filtrar edições (ex: Peters, Urtext, Violin, Complete)...",
            @"work_load_error": @"Erro ao carregar partituras.",
            @"work_meta_composer_fmt": @"Compositor: %@",
            @"work_meta_key_fmt": @"Tonalidade: %@",
            @"work_meta_year_fmt": @"Ano: %@",
            @"work_meta_instr_fmt": @"Instrumentação: %@",
            @"work_empty_none": @"Nenhuma partitura listada nesta página do IMSLP.",
            @"work_empty_filter": @"Nenhuma edição corresponde a este filtro.",
            @"work_editor_fmt": @"Ed.: %@",
            @"work_badge_saved": @"SALVO",
            @"work_badge_download": @"BAIXAR",
            @"work_badge_file": @"ARQ",
            @"work_nonpdf_title": @"Arquivo não-PDF",
            @"work_nonpdf_msg_fmt": @"Este arquivo é .%@ (não é um PDF). O leitor nativo abre apenas partituras em PDF.",

            // Score download
            @"dl_title": @"Download IMSLP",
            @"dl_locating": @"Localizando partitura no IMSLP...",
            @"dl_not_found": @"Arquivo não encontrado no IMSLP.",
            @"dl_copyright_warn": @"Aviso: este arquivo pode ter restrição de direitos autorais na sua região.",
            @"dl_wait_official": @"Aguarde a página oficial de download do IMSLP (toque no link quando aparecer)...",
            @"dl_follow_timer": @"Siga a contagem/aviso do IMSLP abaixo — o PDF abrirá automaticamente no leitor!",
            @"dl_page_error_fmt": @"Erro ao carregar página: %@",
            @"dl_downloading_offline": @"Baixando PDF para sua biblioteca offline...",
            @"dl_downloading_progress_fmt": @"Baixando PDF... %.1f MB / %.1f MB",
            @"dl_downloading_mb_fmt": @"Baixando PDF... %.1f MB",
            @"dl_saved_opening": @"Partitura salva! Abrindo leitor...",
            @"dl_save_failed": @"Falha ao salvar o PDF. Tente tocar no link novamente.",
            @"dl_error_fmt": @"Erro no download: %@",

            // Score reader
            @"reader_open_error": @"Não foi possível abrir este PDF.\nTente baixar novamente.",
            @"reader_mode_1p": @"1 Pág",
            @"reader_mode_2p": @"2 Págs",
            @"reader_mode_scroll": @"Rolar",
            @"reader_light_normal": @"Luz: Normal",
            @"reader_light_sepia": @"Luz: Sépia",
            @"reader_light_dim": @"Luz: Baixa",
            @"reader_jump_btn": @"Ir p/ pág",
            @"reader_jump_title": @"Ir para página",
            @"reader_jump_msg_fmt": @"Digite um número de 1 a %ld:",

            // Library
            @"lib_title": @"Biblioteca Offline",
            @"lib_seg_all": @"Todas",
            @"lib_seg_fav": @"Favoritas ★",
            @"lib_filter_placeholder": @"Filtrar partituras salvas...",
            @"lib_empty_none": @"Nenhuma partitura salva ainda.\n\nVá na aba Buscar, escolha uma obra e baixe qualquer partitura para ler offline aqui!",
            @"lib_empty_fav": @"Nenhuma partitura marcada como favorita (★).",
            @"lib_empty_filter": @"Nenhuma partitura corresponde à busca.",
            @"lib_page_fmt": @"Pág. %ld",
            @"lib_action_fav": @"Favoritar",
            @"lib_action_unfav": @"Desfavoritar",
            @"lib_imported_title": @"Partitura Importada",
            @"lib_imported_composer": @"Importado",
            @"lib_imported_desc": @"PDF Local",
            @"lib_invalid_pdf": @"O arquivo recebido não é um PDF válido.",
            @"lib_invalid_imported_pdf": @"O arquivo importado não é um PDF válido.",

            // Settings
            @"set_title": @"Ajustes",
            @"set_account_title": @"Conta IMSLP",
            @"set_sec_appearance": @"Aparência",
            @"set_sec_reader": @"Leitor de Partituras",
            @"set_sec_account": @"Conta IMSLP (Opcional)",
            @"set_sec_storage": @"Armazenamento e Cache",
            @"set_footer_account": @"Se você tiver assinatura IMSLP, entrar aqui evita a contagem de 15 segundos ao baixar partituras.",
            @"set_footer_version": @"IMSLP Lite v1.1 · Nativo para iOS 12 (UIKit + CoreGraphics)",
            @"set_dark_mode": @"Modo Escuro",
            @"set_language": @"Idioma",
            @"set_language_sheet_title": @"Escolher Idioma",
            @"set_keep_awake": @"Manter tela acesa ao ler",
            @"set_continuous_scroll": @"Abrir em rolagem contínua",
            @"set_two_up": @"Abrir em 2 páginas (lado a lado)",
            @"set_low_light": @"Abrir com luz baixa (modo noturno)",
            @"set_login_imslp": @"Entrar na conta IMSLP",
            @"set_offline_scores": @"Partituras offline",
            @"set_clear_recents": @"Limpar buscas recentes",
            @"set_clear_cache": @"Limpar cache de rede",
            @"set_toast_recents_cleared": @"Buscas recentes apagadas.",
            @"set_toast_cache_cleared": @"Cache de rede limpo.",

            // API errors
            @"api_comm_error": @"Erro na comunicação com o IMSLP.",
            @"api_invalid_response": @"Resposta inválida do IMSLP.",
            @"api_work_not_found": @"Obra não encontrada no IMSLP.",
            @"api_no_scores_page": @"Esta página não possui partituras listadas.",
            @"api_file_id_not_found": @"Não foi possível localizar o ID deste arquivo no IMSLP.",
        };

        enTable = @{
            // Tabs & common
            @"tab_search": @"Search",
            @"tab_library": @"Library",
            @"tab_settings": @"Settings",
            @"common_ok": @"OK",
            @"common_cancel": @"Cancel",
            @"common_done": @"Done",
            @"common_go": @"Go",
            @"common_delete": @"Delete",
            @"common_scores": @"Scores",
            @"common_score": @"Score",

            // Search
            @"search_placeholder_default": @"Search work or composer (e.g. Chopin Ballade)...",
            @"search_placeholder_works": @"Search work (e.g. Ballade Op.23, Nocturne Chopin)...",
            @"search_placeholder_composers": @"Search composer (e.g. Chopin, Bach, Beethoven)...",
            @"search_seg_works": @"Works",
            @"search_seg_composers": @"Composers",
            @"search_error": @"Search error.",
            @"search_no_works": @"No works found.\nTry different keywords or browse the Composers tab.",
            @"search_no_composers": @"No composers found.\nTry searching by last name (e.g. Beethoven, Chopin, Bach).",
            @"search_header_recents": @"Recent Searches",
            @"search_header_popular": @"Popular Composers",
            @"search_header_works_fmt": @"Works (%lu)",
            @"search_header_composers_fmt": @"Composers (%lu)",
            @"search_recent_detail": @"Recent search",
            @"search_view_all_works": @"View all works",
            @"search_composer_detail": @"Composer · tap to view works",

            // Composer works
            @"composer_filter_fmt": @"Filter works by %@...",
            @"composer_load_error": @"Failed to load works.",
            @"composer_empty_none": @"No works found for this composer.",
            @"composer_empty_filter": @"No works match this filter.",
            @"composer_loading_more": @"Loading more works...",
            @"composer_load_more": @"Load more works...",

            // Work detail
            @"work_seg_all": @"All",
            @"work_seg_originals": @"Originals",
            @"work_seg_arrangements": @"Arrangements",
            @"work_filter_placeholder": @"Filter editions (e.g. Peters, Urtext, Violin, Complete)...",
            @"work_load_error": @"Failed to load scores.",
            @"work_meta_composer_fmt": @"Composer: %@",
            @"work_meta_key_fmt": @"Key: %@",
            @"work_meta_year_fmt": @"Year: %@",
            @"work_meta_instr_fmt": @"Instrumentation: %@",
            @"work_empty_none": @"No scores listed on this IMSLP page.",
            @"work_empty_filter": @"No editions match this filter.",
            @"work_editor_fmt": @"Ed.: %@",
            @"work_badge_saved": @"SAVED",
            @"work_badge_download": @"GET",
            @"work_badge_file": @"FILE",
            @"work_nonpdf_title": @"Non-PDF File",
            @"work_nonpdf_msg_fmt": @"This file is .%@ (not a PDF). The native reader only opens PDF sheet music.",

            // Score download
            @"dl_title": @"IMSLP Download",
            @"dl_locating": @"Locating score on IMSLP...",
            @"dl_not_found": @"File not found on IMSLP.",
            @"dl_copyright_warn": @"Notice: this file may be subject to copyright restrictions in your region.",
            @"dl_wait_official": @"Waiting for the official IMSLP download page (tap the link when ready)...",
            @"dl_follow_timer": @"Follow the IMSLP timer/disclaimer below — the PDF will open automatically in the reader!",
            @"dl_page_error_fmt": @"Page load error: %@",
            @"dl_downloading_offline": @"Downloading PDF to your offline library...",
            @"dl_downloading_progress_fmt": @"Downloading PDF... %.1f MB / %.1f MB",
            @"dl_downloading_mb_fmt": @"Downloading PDF... %.1f MB",
            @"dl_saved_opening": @"Score saved! Opening reader...",
            @"dl_save_failed": @"Failed to save PDF. Please tap the download link again.",
            @"dl_error_fmt": @"Download error: %@",

            // Score reader
            @"reader_open_error": @"Could not open this PDF.\nPlease try downloading it again.",
            @"reader_mode_1p": @"1 Page",
            @"reader_mode_2p": @"2 Pages",
            @"reader_mode_scroll": @"Scroll",
            @"reader_light_normal": @"Light: Normal",
            @"reader_light_sepia": @"Light: Sepia",
            @"reader_light_dim": @"Light: Dim",
            @"reader_jump_btn": @"Go to pg",
            @"reader_jump_title": @"Jump to Page",
            @"reader_jump_msg_fmt": @"Enter a page number from 1 to %ld:",

            // Library
            @"lib_title": @"Offline Library",
            @"lib_seg_all": @"All",
            @"lib_seg_fav": @"Favorites ★",
            @"lib_filter_placeholder": @"Filter saved scores...",
            @"lib_empty_none": @"No saved scores yet.\n\nGo to the Search tab, pick a work, and download any score to read offline here!",
            @"lib_empty_fav": @"No scores marked as favorite (★).",
            @"lib_empty_filter": @"No scores match this filter.",
            @"lib_page_fmt": @"Pg. %ld",
            @"lib_action_fav": @"Favorite",
            @"lib_action_unfav": @"Unfavorite",
            @"lib_imported_title": @"Imported Score",
            @"lib_imported_composer": @"Imported",
            @"lib_imported_desc": @"Local PDF",
            @"lib_invalid_pdf": @"The downloaded file is not a valid PDF.",
            @"lib_invalid_imported_pdf": @"The imported file is not a valid PDF.",

            // Settings
            @"set_title": @"Settings",
            @"set_account_title": @"IMSLP Account",
            @"set_sec_appearance": @"Appearance",
            @"set_sec_reader": @"Score Reader",
            @"set_sec_account": @"IMSLP Account (Optional)",
            @"set_sec_storage": @"Storage & Cache",
            @"set_footer_account": @"If you have an IMSLP membership, signing in here skips the 15-second download timer.",
            @"set_footer_version": @"IMSLP Lite v1.1 · Native for iOS 12 (UIKit + CoreGraphics)",
            @"set_dark_mode": @"Dark Mode",
            @"set_language": @"Language",
            @"set_language_sheet_title": @"Choose Language",
            @"set_keep_awake": @"Keep screen awake while reading",
            @"set_continuous_scroll": @"Open in continuous scroll",
            @"set_two_up": @"Open in 2-page spread",
            @"set_low_light": @"Open in low-light (dim) mode",
            @"set_login_imslp": @"Sign in to IMSLP account",
            @"set_offline_scores": @"Offline scores",
            @"set_clear_recents": @"Clear recent searches",
            @"set_clear_cache": @"Clear network cache",
            @"set_toast_recents_cleared": @"Recent searches cleared.",
            @"set_toast_cache_cleared": @"Network cache cleared.",

            // API errors
            @"api_comm_error": @"Failed to communicate with IMSLP.",
            @"api_invalid_response": @"Invalid response from IMSLP.",
            @"api_work_not_found": @"Work not found on IMSLP.",
            @"api_no_scores_page": @"No scores listed on this page.",
            @"api_file_id_not_found": @"Could not locate this file ID on IMSLP.",
        };
    });
    return [langCode isEqualToString:kIMSLPLangPortugueseBR] ? ptTable : enTable;
}

+ (NSString *)stringForKey:(NSString *)key {
    NSDictionary<NSString *, NSString *> *table = [self tableForLanguage:[self currentLanguage]];
    return table[key] ?: key;
}

@end
