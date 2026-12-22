//
//  CRimeBridge.mm
//  RimeKit / CRimeBridge
//
//  直接对接 librime 1.16.1 的 RimeApi（rime_get_api()），不做额外抽象。
//

#import "CRimeBridge.h"

#include "rime_api.h"

#include <cstring>
#include <string>

// librime（glog）是进程级单次初始化：RimeInitialize 会调用 InitGoogleLogging，
// RimeFinalize 之后再次初始化会触发 glog 的 "called InitGoogleLogging() twice" 致命错误。
// 这里用进程级状态机阻止二次初始化，让上层拿到 NO/初始化失败而不是直接崩溃。
typedef NS_ENUM(NSInteger, CRimeProcessState) {
    CRimeProcessUninitialized = 0,
    CRimeProcessInitialized,
    CRimeProcessFinalized,
};
static CRimeProcessState sProcessState = CRimeProcessUninitialized;

@implementation CRimeTraits

- (instancetype)initWithSharedDataDir:(NSString *)sharedDataDir
                          userDataDir:(NSString *)userDataDir
                               logDir:(NSString *)logDir {
    self = [super init];
    if (self) {
        _sharedDataDir = [sharedDataDir copy];
        _userDataDir = [userDataDir copy];
        _logDir = [logDir copy];
        _prebuiltDataDir = nil;
        _stagingDir = nil;
        _distributionName = @"CyIME";
        _distributionCodeName = @"cyime";
        _distributionVersion = @"0.1.0";
        _appName = @"rime.cyime";
        _minLogLevel = 1;
    }
    return self;
}

@end

@implementation CRimeSnapshot
@end

@implementation CRimeSession

- (instancetype)initWithSessionId:(uintptr_t)sessionId {
    self = [super init];
    if (self) {
        _sessionId = sessionId;
    }
    return self;
}

@end

@implementation CRimeEngine {
    RimeApi *_api;
    std::string _sharedDataDir;
    std::string _userDataDir;
    std::string _logDir;
    std::string _prebuiltDataDir;
    std::string _stagingDir;
    std::string _distributionName;
    std::string _distributionCodeName;
    std::string _distributionVersion;
    std::string _appName;
    int _minLogLevel;
    BOOL _initialized;
}

+ (NSString *)librimeVersion {
    RimeApi *api = rime_get_api();
    if (!api || !RIME_API_AVAILABLE(api, get_version)) {
        return @"";
    }
    const char *version = api->get_version();
    return version ? @(version) : @"";
}

- (instancetype)initWithTraits:(CRimeTraits *)traits {
    self = [super init];
    if (self) {
        _api = rime_get_api();
        _sharedDataDir = traits.sharedDataDir.UTF8String ?: "";
        _userDataDir = traits.userDataDir.UTF8String ?: "";
        _logDir = traits.logDir.UTF8String ?: "";
        _prebuiltDataDir = traits.prebuiltDataDir.UTF8String ?: "";
        _stagingDir = traits.stagingDir.UTF8String ?: "";
        _distributionName = traits.distributionName.UTF8String ?: "CyIME";
        _distributionCodeName = traits.distributionCodeName.UTF8String ?: "cyime";
        _distributionVersion = traits.distributionVersion.UTF8String ?: "0.1.0";
        _appName = traits.appName.UTF8String ?: "rime.cyime";
        _minLogLevel = traits.minLogLevel;
        _initialized = NO;
    }
    return self;
}

- (void)fillTraits:(RimeTraits *)traits {
    std::memset(traits, 0, sizeof(RimeTraits));
    RIME_STRUCT_INIT(RimeTraits, *traits);
    traits->shared_data_dir = _sharedDataDir.c_str();
    traits->user_data_dir = _userDataDir.c_str();
    traits->log_dir = _logDir.c_str();
    traits->distribution_name = _distributionName.c_str();
    traits->distribution_code_name = _distributionCodeName.c_str();
    traits->distribution_version = _distributionVersion.c_str();
    traits->app_name = _appName.c_str();
    traits->min_log_level = _minLogLevel;
    // modules = NULL：加载 librime 内置模块（默认插件集合）。
    traits->modules = NULL;
    traits->prebuilt_data_dir = _prebuiltDataDir.empty() ? NULL : _prebuiltDataDir.c_str();
    traits->staging_dir = _stagingDir.empty() ? NULL : _stagingDir.c_str();
}

- (BOOL)initializeEngine {
    if (_initialized) {
        return YES;
    }
    // 进程内已有引擎完成过初始化（librime 为全局状态）：直接复用，不再调用 setup/initialize。
    if (sProcessState == CRimeProcessInitialized) {
        _initialized = YES;
        return YES;
    }
    // 已 finalize 的进程无法再次初始化（glog 限制），返回失败由上层处理。
    if (sProcessState == CRimeProcessFinalized) {
        return NO;
    }
    if (!_api) {
        _api = rime_get_api();
    }
    if (!_api || !RIME_API_AVAILABLE(_api, setup) || !RIME_API_AVAILABLE(_api, initialize)) {
        return NO;
    }
    RimeTraits traits;
    [self fillTraits:&traits];
    _api->setup(&traits);
    _api->initialize(&traits);
    _initialized = YES;
    sProcessState = CRimeProcessInitialized;
    return YES;
}

- (void)finalizeEngine {
    if (!_initialized) {
        return;
    }
    if (_api && RIME_API_AVAILABLE(_api, finalize)) {
        _api->finalize();
    }
    _initialized = NO;
    sProcessState = CRimeProcessFinalized;
}

- (BOOL)deployWithFullCheck:(BOOL)fullCheck {
    if (!_initialized || !_api || !RIME_API_AVAILABLE(_api, start_maintenance)) {
        return NO;
    }
    Bool started = _api->start_maintenance(fullCheck ? True : False);
    if (started) {
        if (RIME_API_AVAILABLE(_api, join_maintenance_thread)) {
            _api->join_maintenance_thread();
        }
        return YES;
    }
    // 已经在维护中：等它结束即可。
    if (RIME_API_AVAILABLE(_api, is_maintenance_mode) && _api->is_maintenance_mode()) {
        if (RIME_API_AVAILABLE(_api, join_maintenance_thread)) {
            _api->join_maintenance_thread();
        }
        return YES;
    }
    return NO;
}

- (BOOL)isMaintenanceMode {
    if (!_api || !RIME_API_AVAILABLE(_api, is_maintenance_mode)) {
        return NO;
    }
    return _api->is_maintenance_mode() ? YES : NO;
}

- (nullable CRimeSession *)createSession {
    if (!_initialized || !_api || !RIME_API_AVAILABLE(_api, create_session)) {
        return nil;
    }
    RimeSessionId sessionId = _api->create_session();
    if (sessionId == 0) {
        return nil;
    }
    return [[CRimeSession alloc] initWithSessionId:(uintptr_t)sessionId];
}

- (void)destroySession:(CRimeSession *)session {
    if (!_initialized || !_api || session.sessionId == 0 ||
        !RIME_API_AVAILABLE(_api, destroy_session)) {
        return;
    }
    _api->destroy_session((RimeSessionId)session.sessionId);
}

- (BOOL)selectSchema:(NSString *)schemaId session:(CRimeSession *)session {
    if (!_initialized || !_api || session.sessionId == 0 ||
        !RIME_API_AVAILABLE(_api, select_schema)) {
        return NO;
    }
    return _api->select_schema((RimeSessionId)session.sessionId, schemaId.UTF8String) ? YES : NO;
}

- (nullable NSString *)currentSchemaIdForSession:(CRimeSession *)session {
    if (!_initialized || !_api || session.sessionId == 0 ||
        !RIME_API_AVAILABLE(_api, get_current_schema)) {
        return nil;
    }
    char buffer[256] = {0};
    if (!_api->get_current_schema((RimeSessionId)session.sessionId, buffer, sizeof(buffer))) {
        return nil;
    }
    return [NSString stringWithUTF8String:buffer];
}

#pragma mark - Output helpers

- (nullable NSString *)takeCommitForSession:(RimeSessionId)sessionId {
    if (!_api || !RIME_API_AVAILABLE(_api, get_commit)) {
        return nil;
    }
    RIME_STRUCT(RimeCommit, commit);
    NSString *text = nil;
    if (_api->get_commit(sessionId, &commit)) {
        if (commit.text) {
            text = @(commit.text);
        }
        if (RIME_API_AVAILABLE(_api, free_commit)) {
            _api->free_commit(&commit);
        }
    }
    return text;
}

- (CRimeSnapshot *)snapshotForSession:(RimeSessionId)sessionId
                           commitText:(nullable NSString *)commitText
                           keyHandled:(BOOL)keyHandled {
    CRimeSnapshot *snapshot = [[CRimeSnapshot alloc] init];
    snapshot.preedit = @"";
    snapshot.commitPreview = @"";
    snapshot.commitText = commitText;
    snapshot.candidates = @[];
    snapshot.highlightedIndex = -1;
    snapshot.pageSize = 0;
    snapshot.pageNo = 0;
    snapshot.isLastPage = YES;
    snapshot.keyHandled = keyHandled;

    if (!_api || !RIME_API_AVAILABLE(_api, get_context)) {
        return snapshot;
    }

    RIME_STRUCT(RimeContext, context);
    if (_api->get_context(sessionId, &context)) {
        const char *preedit = context.composition.preedit;
        snapshot.preedit = preedit ? @(preedit) : @"";
        const char *preview = context.commit_text_preview;
        snapshot.commitPreview = preview ? @(preview) : @"";

        NSMutableArray<NSString *> *candidates =
            [NSMutableArray arrayWithCapacity:(NSUInteger)MAX(context.menu.num_candidates, 0)];
        for (int i = 0; i < context.menu.num_candidates; i++) {
            const char *text = context.menu.candidates[i].text;
            [candidates addObject:text ? @(text) : @""];
        }
        snapshot.candidates = candidates;
        snapshot.highlightedIndex = context.menu.highlighted_candidate_index;
        snapshot.pageSize = context.menu.page_size;
        snapshot.pageNo = context.menu.page_no;
        snapshot.isLastPage = context.menu.is_last_page ? YES : NO;

        if (RIME_API_AVAILABLE(_api, free_context)) {
            _api->free_context(&context);
        }
    }
    return snapshot;
}

#pragma mark - Input

- (nullable CRimeSnapshot *)processKey:(int)keycode
                                  mask:(int)mask
                               session:(CRimeSession *)session {
    if (!_initialized || !_api || session.sessionId == 0 ||
        !RIME_API_AVAILABLE(_api, process_key)) {
        return nil;
    }
    RimeSessionId sessionId = (RimeSessionId)session.sessionId;
    Bool handled = _api->process_key(sessionId, keycode, mask);
    NSString *commitText = [self takeCommitForSession:sessionId];
    return [self snapshotForSession:sessionId
                         commitText:commitText
                         keyHandled:handled ? YES : NO];
}

- (nullable CRimeSnapshot *)selectCandidateOnCurrentPage:(NSInteger)index
                                                 session:(CRimeSession *)session {
    if (!_initialized || !_api || session.sessionId == 0 ||
        !RIME_API_AVAILABLE(_api, select_candidate_on_current_page)) {
        return nil;
    }
    RimeSessionId sessionId = (RimeSessionId)session.sessionId;
    Bool selected = _api->select_candidate_on_current_page(sessionId, (size_t)index);
    if (!selected) {
        return nil;
    }
    NSString *commitText = [self takeCommitForSession:sessionId];
    return [self snapshotForSession:sessionId commitText:commitText keyHandled:YES];
}

- (nullable CRimeSnapshot *)clearCompositionForSession:(CRimeSession *)session {
    if (!_initialized || !_api || session.sessionId == 0 ||
        !RIME_API_AVAILABLE(_api, clear_composition)) {
        return nil;
    }
    RimeSessionId sessionId = (RimeSessionId)session.sessionId;
    _api->clear_composition(sessionId);
    return [self snapshotForSession:sessionId commitText:nil keyHandled:YES];
}

- (BOOL)setOption:(NSString *)option
            value:(BOOL)value
          session:(CRimeSession *)session {
    if (!_initialized || !_api || session.sessionId == 0 ||
        !RIME_API_AVAILABLE(_api, set_option)) {
        return NO;
    }
    _api->set_option((RimeSessionId)session.sessionId, option.UTF8String,
                     value ? True : False);
    return YES;
}

- (BOOL)syncUserData {
    if (!_initialized || !_api || !RIME_API_AVAILABLE(_api, sync_user_data)) {
        return NO;
    }
    return _api->sync_user_data() ? YES : NO;
}

@end
