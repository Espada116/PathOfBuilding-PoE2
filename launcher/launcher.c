// Better Builder launcher: starts the program in the runtime folder next to it.
// Build with build.sh (needs mingw-w64).
#include <windows.h>
#include <wchar.h>

#define PATH_SIZE 32768
static const wchar_t *title = L"Better Builder";
static wchar_t folder[PATH_SIZE], program[PATH_SIZE], command[PATH_SIZE + 2], message[1024];

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, PWSTR args, int show)
{
	DWORD length = GetModuleFileNameW(NULL, folder, PATH_SIZE);
	wchar_t *slash = length && length < PATH_SIZE - 80 ? wcsrchr(folder, L'\\') : NULL;
	if (!slash) {
		MessageBoxW(NULL, L"Better Builder couldn't find its own folder. Move it to a shorter path and try again.", title, MB_ICONERROR);
		return 1;
	}
	wcscpy(slash + 1, L"runtime");
	wcscpy(program, folder);
	wcscat(program, L"\\Path{space}of{space}Building-PoE2.exe");
	if (GetFileAttributesW(program) == INVALID_FILE_ATTRIBUTES) {
		MessageBoxW(NULL, L"The \"runtime\" folder is missing. Keep Better Builder.exe in the same folder as \"runtime\" and \"src\".\n\nTo open it from somewhere else, make a shortcut to it instead of moving it.", title, MB_ICONERROR);
		return 1;
	}
	wcscpy(command, L"\"");
	wcscat(command, program);
	wcscat(command, L"\"");

	STARTUPINFOW startup = { .cb = sizeof(startup) };
	PROCESS_INFORMATION process;
	if (!CreateProcessW(program, command, NULL, NULL, FALSE, 0, NULL, folder, &startup, &process)) {
		swprintf(message, 1024, L"Windows couldn't start Better Builder (error %lu).", GetLastError());
		MessageBoxW(NULL, message, title, MB_ICONERROR);
		return 1;
	}
	AllowSetForegroundWindow(process.dwProcessId);
	CloseHandle(process.hThread);
	CloseHandle(process.hProcess);
	return 0;
}
