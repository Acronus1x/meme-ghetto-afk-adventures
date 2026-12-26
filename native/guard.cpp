#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <string>
#include "gdextension_interface.h"

// The non-inheritable kernel handle, never the existence or contents of
// the file, is the lock. Keep it open for the entire game lifetime.
static HANDLE gate = INVALID_HANDLE_VALUE;
static void publish(DWORD status) {
    auto key = L"MGA_GUARD_" + std::to_wstring(GetCurrentProcessId());
    SetEnvironmentVariableW(key.c_str(), std::to_wstring(status).c_str());
}
static void release_guard() {
    if (gate != INVALID_HANDLE_VALUE) {
        CloseHandle(gate);
        gate = INVALID_HANDLE_VALUE;
    }
}
static void initialize(void *, GDExtensionInitializationLevel level) {
    if (level == GDEXTENSION_INITIALIZATION_EDITOR) {
        release_guard(); // project import and editor must not block players
        return;
    }
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    wchar_t buffer[32768];
    DWORD n = GetEnvironmentVariableW(L"APPDATA", buffer, 32768);
    if (!n || n >= 32768) { publish(ERROR_BAD_PATHNAME); return; }
    std::wstring dir = std::wstring(buffer, n) + L"\\MemeGhettoAFKAdventures";
    if (!CreateDirectoryW(dir.c_str(), nullptr)) {
        DWORD code = GetLastError();
        if (code != ERROR_ALREADY_EXISTS) { publish(code); return; }
    }
    gate = CreateFileW((dir + L"\\instance.lock").c_str(),
        GENERIC_READ | GENERIC_WRITE, 0, nullptr, OPEN_ALWAYS,
        FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    DWORD code = gate == INVALID_HANDLE_VALUE ? GetLastError() : ERROR_SUCCESS;
    publish(code);
}
static void shutdown_guard(void *, GDExtensionInitializationLevel level) {
    if (level == GDEXTENSION_INITIALIZATION_SCENE) release_guard();
}
extern "C" __declspec(dllexport) GDExtensionBool mga_guard_init(
    GDExtensionInterfaceGetProcAddress, GDExtensionClassLibraryPtr,
    GDExtensionInitialization *init) {
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->userdata = nullptr;
    init->initialize = initialize;
    init->deinitialize = shutdown_guard;
    return 1;
}
