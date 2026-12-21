#include "flutter_window.h"

#include <windows.h>
#include <wincred.h>
#include <taskschd.h>
#include <comdef.h>
#include <wincrypt.h>
#include <shlobj.h>
#include <shobjidl.h>
#include <propkey.h>
#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.UI.Notifications.h>
#include <winrt/base.h>

#include <algorithm>
#include <cwchar>
#include <exception>
#include <filesystem>
#include <map>
#include <optional>
#include <string>
#include <variant>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr wchar_t kPersonalSpaceAppUserModelId[] =
    L"PersonalSpace.Desktop";

bool ConvertUtf8ToWide(const std::string& input, std::wstring* output);

HRESULT EnsureNotificationShortcut() {
  HRESULT hr = SetCurrentProcessExplicitAppUserModelID(
      kPersonalSpaceAppUserModelId);
  if (FAILED(hr)) return hr;

  PWSTR programs = nullptr;
  hr = SHGetKnownFolderPath(FOLDERID_Programs, KF_FLAG_CREATE, nullptr,
                            &programs);
  if (FAILED(hr)) return hr;
  std::filesystem::path shortcut_path(programs);
  CoTaskMemFree(programs);
  shortcut_path /= L"Personal Space.lnk";

  std::vector<wchar_t> executable(32768);
  const DWORD executable_length = GetModuleFileNameW(
      nullptr, executable.data(), static_cast<DWORD>(executable.size()));
  if (executable_length == 0 || executable_length >= executable.size()) {
    return HRESULT_FROM_WIN32(GetLastError());
  }

  IShellLinkW* link = nullptr;
  hr = CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                        IID_IShellLinkW, reinterpret_cast<void**>(&link));
  if (FAILED(hr)) return hr;
  hr = link->SetPath(executable.data());
  if (SUCCEEDED(hr)) hr = link->SetDescription(L"Personal Space");

  IPropertyStore* properties = nullptr;
  if (SUCCEEDED(hr)) {
    hr = link->QueryInterface(IID_IPropertyStore,
                              reinterpret_cast<void**>(&properties));
  }
  if (SUCCEEDED(hr)) {
    PROPVARIANT app_id{};
    app_id.vt = VT_LPWSTR;
    app_id.pwszVal = const_cast<PWSTR>(kPersonalSpaceAppUserModelId);
    hr = properties->SetValue(PKEY_AppUserModel_ID, app_id);
    if (SUCCEEDED(hr)) hr = properties->Commit();
    properties->Release();
  }

  IPersistFile* persist = nullptr;
  if (SUCCEEDED(hr)) {
    hr = link->QueryInterface(IID_IPersistFile,
                              reinterpret_cast<void**>(&persist));
  }
  if (SUCCEEDED(hr)) {
    hr = persist->Save(shortcut_path.c_str(), TRUE);
    persist->Release();
  }
  link->Release();
  return hr;
}

std::wstring EscapeXml(const std::wstring& value) {
  std::wstring escaped;
  escaped.reserve(value.size());
  for (wchar_t character : value) {
    switch (character) {
      case L'&': escaped += L"&amp;"; break;
      case L'<': escaped += L"&lt;"; break;
      case L'>': escaped += L"&gt;"; break;
      case L'\"': escaped += L"&quot;"; break;
      case L'\'': escaped += L"&apos;"; break;
      default: escaped.push_back(character); break;
    }
  }
  return escaped;
}

HRESULT ShowSystemNotification(const std::string& title,
                               const std::string& body) {
  std::wstring wide_title;
  std::wstring wide_body;
  if (!ConvertUtf8ToWide(title, &wide_title) ||
      !ConvertUtf8ToWide(body, &wide_body)) {
    return E_INVALIDARG;
  }
  HRESULT hr = EnsureNotificationShortcut();
  if (FAILED(hr)) return hr;

  try {
    winrt::init_apartment(winrt::apartment_type::single_threaded);
    winrt::Windows::Data::Xml::Dom::XmlDocument document;
    const std::wstring xml =
        L"<toast><visual><binding template=\"ToastGeneric\"><text>" +
        EscapeXml(wide_title) + L"</text><text>" + EscapeXml(wide_body) +
        L"</text></binding></visual></toast>";
    document.LoadXml(xml);
    winrt::Windows::UI::Notifications::ToastNotification notification(
        document);
    auto notifier =
        winrt::Windows::UI::Notifications::ToastNotificationManager::
            CreateToastNotifier(kPersonalSpaceAppUserModelId);
    notifier.Show(notification);
    return S_OK;
  } catch (const winrt::hresult_error& error) {
    return error.code();
  }
}

bool ConvertUtf8ToWide(const std::string& input, std::wstring* output) {
  if (input.empty()) {
    output->clear();
    return true;
  }
  const int required = MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, input.data(),
      static_cast<int>(input.size()), nullptr, 0);
  if (required <= 0) return false;
  output->resize(required);
  return MultiByteToWideChar(
             CP_UTF8, MB_ERR_INVALID_CHARS, input.data(),
             static_cast<int>(input.size()), output->data(), required) ==
         required;
}

bool ConvertWideToUtf8(const std::wstring& input, std::string* output) {
  if (input.empty()) {
    output->clear();
    return true;
  }
  const int required = WideCharToMultiByte(
      CP_UTF8, WC_ERR_INVALID_CHARS, input.data(),
      static_cast<int>(input.size()), nullptr, 0, nullptr, nullptr);
  if (required <= 0) return false;
  output->resize(required);
  return WideCharToMultiByte(
             CP_UTF8, WC_ERR_INVALID_CHARS, input.data(),
             static_cast<int>(input.size()), output->data(), required, nullptr,
             nullptr) == required;
}

const std::string* GetStringArgument(
    const flutter::EncodableMap* arguments, const char* name) {
  if (arguments == nullptr) return nullptr;
  const auto found = arguments->find(flutter::EncodableValue(name));
  if (found == arguments->end()) return nullptr;
  return std::get_if<std::string>(&found->second);
}

std::wstring CredentialTarget(const std::string& key) {
  std::wstring wide_key;
  if (!ConvertUtf8ToWide(key, &wide_key)) return {};
  return std::wstring(L"Personal Space/") + wide_key;
}

std::wstring ReminderTaskName(const std::string& id) {
  std::wstring name = L"PersonalSpaceReminder_";
  for (const char ch : id) {
    if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
        (ch >= '0' && ch <= '9') || ch == '-') {
      name.push_back(static_cast<wchar_t>(ch));
    }
  }
  return name;
}

bool Base64Utf16(const std::wstring& value, std::wstring* encoded) {
  DWORD required = 0;
  const auto* bytes = reinterpret_cast<const BYTE*>(value.data());
  const DWORD size = static_cast<DWORD>(value.size() * sizeof(wchar_t));
  if (!CryptBinaryToStringW(bytes, size, CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF,
                            nullptr, &required)) return false;
  std::vector<wchar_t> buffer(required);
  if (!CryptBinaryToStringW(bytes, size, CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF,
                            buffer.data(), &required)) return false;
  encoded->assign(buffer.data());
  return true;
}

HRESULT ConnectTaskService(ITaskService** service) {
  HRESULT hr = CoCreateInstance(CLSID_TaskScheduler, nullptr, CLSCTX_INPROC_SERVER,
                                IID_ITaskService, reinterpret_cast<void**>(service));
  if (FAILED(hr)) return hr;
  VARIANT empty;
  VariantInit(&empty);
  return (*service)->Connect(empty, empty, empty, empty);
}

HRESULT ScheduleReminderTask(const std::string& id, const std::string& local_start,
                             const std::string& recurrence, int weekday_bit,
                             const std::string& local_end) {
  std::wstring task_name = ReminderTaskName(id);
  if (task_name.size() <= 23) return E_INVALIDARG;
  std::wstring start_wide;
  std::wstring end_wide;
  if (!ConvertUtf8ToWide(local_start, &start_wide) || start_wide.size() < 19 ||
      (!local_end.empty() && !ConvertUtf8ToWide(local_end, &end_wide))) return E_INVALIDARG;
  start_wide.resize(19);
  if (!end_wide.empty() && end_wide.size() >= 10) end_wide = end_wide.substr(0, 10) + L"T23:59:59";

  std::vector<wchar_t> executable(32768);
  const DWORD executable_length = GetModuleFileNameW(nullptr, executable.data(),
                                                       static_cast<DWORD>(executable.size()));
  if (executable_length == 0 || executable_length >= executable.size()) return HRESULT_FROM_WIN32(GetLastError());
  std::wstring executable_path(executable.data(), executable_length);
  std::wstring escaped_path;
  for (wchar_t c : executable_path) {
    escaped_path.push_back(c);
    if (c == L'\'') escaped_path.push_back(L'\'');
  }
  const std::wstring script = L"if (-not (Get-Process -Name 'personal_space' -ErrorAction SilentlyContinue)) { Start-Process -FilePath '" +
      escaped_path + L"' -ArgumentList '--reminder-wakeup' }";
  std::wstring encoded_script;
  if (!Base64Utf16(script, &encoded_script)) return HRESULT_FROM_WIN32(GetLastError());

  wchar_t system_directory[MAX_PATH] = {};
  const UINT system_length = GetSystemDirectoryW(system_directory, MAX_PATH);
  if (system_length == 0 || system_length >= MAX_PATH) return HRESULT_FROM_WIN32(GetLastError());
  std::wstring powershell(system_directory, system_length);
  powershell += L"\\WindowsPowerShell\\v1.0\\powershell.exe";

  ITaskService* service = nullptr;
  HRESULT hr = ConnectTaskService(&service);
  if (FAILED(hr)) { if (service) service->Release(); return hr; }
  ITaskDefinition* definition = nullptr;
  hr = service->NewTask(0, &definition);
  if (FAILED(hr)) { service->Release(); return hr; }

  IRegistrationInfo* registration = nullptr;
  if (SUCCEEDED(definition->get_RegistrationInfo(&registration))) {
    registration->put_Description(_bstr_t(L"Personal Space study reminder"));
    registration->Release();
  }
  ITaskSettings* settings = nullptr;
  if (SUCCEEDED(definition->get_Settings(&settings))) {
    settings->put_StartWhenAvailable(VARIANT_TRUE);
    settings->put_WakeToRun(VARIANT_TRUE);
    settings->put_DisallowStartIfOnBatteries(VARIANT_FALSE);
    settings->put_StopIfGoingOnBatteries(VARIANT_FALSE);
    settings->Release();
  }
  IPrincipal* principal = nullptr;
  if (SUCCEEDED(definition->get_Principal(&principal))) {
    principal->put_LogonType(TASK_LOGON_INTERACTIVE_TOKEN);
    principal->put_RunLevel(TASK_RUNLEVEL_LUA);
    principal->Release();
  }

  ITriggerCollection* triggers = nullptr;
  hr = definition->get_Triggers(&triggers);
  if (SUCCEEDED(hr)) {
    TASK_TRIGGER_TYPE2 type = TASK_TRIGGER_TIME;
    if (recurrence == "daily") type = TASK_TRIGGER_DAILY;
    if (recurrence == "weekly") type = TASK_TRIGGER_WEEKLY;
    ITrigger* trigger = nullptr;
    hr = triggers->Create(type, &trigger);
    if (SUCCEEDED(hr)) {
      hr = trigger->put_Id(_bstr_t(L"ReminderTrigger"));
      if (SUCCEEDED(hr)) {
        hr = trigger->put_StartBoundary(_bstr_t(start_wide.c_str()));
      }
      if (SUCCEEDED(hr) && !end_wide.empty()) {
        hr = trigger->put_EndBoundary(_bstr_t(end_wide.c_str()));
      }
      if (SUCCEEDED(hr) && type == TASK_TRIGGER_DAILY) {
        IDailyTrigger* daily = nullptr;
        hr = trigger->QueryInterface(IID_IDailyTrigger,
                                     reinterpret_cast<void**>(&daily));
        if (SUCCEEDED(hr)) {
          hr = daily->put_DaysInterval(1);
          daily->Release();
        }
      } else if (SUCCEEDED(hr) && type == TASK_TRIGGER_WEEKLY) {
        IWeeklyTrigger* weekly = nullptr;
        hr = trigger->QueryInterface(IID_IWeeklyTrigger,
                                     reinterpret_cast<void**>(&weekly));
        if (SUCCEEDED(hr)) {
          hr = weekly->put_DaysOfWeek(static_cast<short>(weekday_bit));
          if (SUCCEEDED(hr)) hr = weekly->put_WeeksInterval(1);
          weekly->Release();
        }
      }
      trigger->Release();
    }
    triggers->Release();
  }
  if (SUCCEEDED(hr)) {
    IActionCollection* actions = nullptr;
    hr = definition->get_Actions(&actions);
    if (SUCCEEDED(hr)) {
      IAction* action = nullptr;
      hr = actions->Create(TASK_ACTION_EXEC, &action);
      if (SUCCEEDED(hr)) {
        IExecAction* execute = nullptr;
        hr = action->QueryInterface(IID_IExecAction, reinterpret_cast<void**>(&execute));
        if (SUCCEEDED(hr)) {
          execute->put_Path(_bstr_t(powershell.c_str()));
          execute->put_Arguments(_bstr_t((L"-NoProfile -WindowStyle Hidden -EncodedCommand " + encoded_script).c_str()));
          execute->Release();
        }
        action->Release();
      }
      actions->Release();
    }
  }

  if (SUCCEEDED(hr)) {
    IRegisteredTask* registered = nullptr;
    ITaskFolder* root_folder = nullptr;
    VARIANT empty;
    VariantInit(&empty);
    hr = service->GetFolder(_bstr_t(L"\\"), &root_folder);
    if (SUCCEEDED(hr)) {
      hr = root_folder->RegisterTaskDefinition(_bstr_t(task_name.c_str()), definition,
          TASK_CREATE_OR_UPDATE, empty, empty, TASK_LOGON_INTERACTIVE_TOKEN,
          _variant_t(L""), &registered);
    }
    if (registered) registered->Release();
    if (root_folder) root_folder->Release();
  }
  definition->Release();
  service->Release();
  return hr;
}

HRESULT CancelReminderTask(const std::string& id) {
  ITaskService* service = nullptr;
  HRESULT hr = ConnectTaskService(&service);
  if (FAILED(hr)) { if (service) service->Release(); return hr; }
  ITaskFolder* folder = nullptr;
  hr = service->GetFolder(_bstr_t(L"\\"), &folder);
  if (SUCCEEDED(hr)) {
    hr = folder->DeleteTask(_bstr_t(ReminderTaskName(id).c_str()), 0);
    if (hr == HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND)) hr = S_OK;
    folder->Release();
  }
  service->Release();
  return hr;
}

bool PathExists(const std::filesystem::path& path) {
  return GetFileAttributesW(path.c_str()) != INVALID_FILE_ATTRIBUTES;
}

std::wstring FindJavaExecutable() {
  std::vector<wchar_t> java_home(32768);
  const DWORD java_home_length = GetEnvironmentVariableW(
      L"JAVA_HOME", java_home.data(), static_cast<DWORD>(java_home.size()));
  if (java_home_length > 0 && java_home_length < java_home.size()) {
    const auto candidate = std::filesystem::path(java_home.data()) / L"bin" /
                           L"java.exe";
    if (PathExists(candidate)) return candidate.wstring();
  }

  std::vector<wchar_t> program_files(32768);
  const DWORD program_files_length = GetEnvironmentVariableW(
      L"ProgramFiles", program_files.data(),
      static_cast<DWORD>(program_files.size()));
  if (program_files_length > 0 &&
      program_files_length < program_files.size()) {
    const auto java_directory =
        std::filesystem::path(program_files.data()) / L"Java";
    std::error_code error;
    int best_major = -1;
    std::wstring best_path;
    for (std::filesystem::directory_iterator item(java_directory, error), end;
         !error && item != end; item.increment(error)) {
      const auto name = item->path().filename().wstring();
      if (name.rfind(L"jdk-", 0) != 0) continue;
      const auto dot = name.find(L'.', 4);
      const auto version = name.substr(4, dot == std::wstring::npos
                                              ? std::wstring::npos
                                              : dot - 4);
      try {
        const int major = std::stoi(version);
        const auto candidate = item->path() / L"bin" / L"java.exe";
        if (major > best_major && PathExists(candidate)) {
          best_major = major;
          best_path = candidate.wstring();
        }
      } catch (const std::exception&) {
        continue;
      }
    }
    if (!best_path.empty()) return best_path;
  }

  std::vector<wchar_t> java_path(32768);
  const DWORD java_length = SearchPathW(
      nullptr, L"java.exe", nullptr, static_cast<DWORD>(java_path.size()),
      java_path.data(), nullptr);
  if (java_length > 0 && java_length < java_path.size()) {
    return std::wstring(java_path.data(), java_length);
  }
  return {};
}

std::filesystem::path FindBackendDirectory() {
  std::vector<wchar_t> executable(32768);
  const DWORD length = GetModuleFileNameW(
      nullptr, executable.data(), static_cast<DWORD>(executable.size()));
  if (length == 0 || length >= executable.size()) return {};

  auto directory = std::filesystem::path(executable.data(), executable.data() + length)
                       .parent_path();
  for (int level = 0; level < 12 && !directory.empty(); ++level) {
    const auto backend = directory / L"backend";
    if (PathExists(backend / L"target" / L"personal-space-api-v2.jar")) {
      return backend;
    }
    const auto parent = directory.parent_path();
    if (parent == directory) break;
    directory = parent;
  }
  return {};
}

struct EnvironmentNameLess {
  bool operator()(const std::wstring& left,
                  const std::wstring& right) const {
    return _wcsicmp(left.c_str(), right.c_str()) < 0;
  }
};

std::vector<wchar_t> MakeBackendEnvironment(const std::wstring& api_key) {
  std::map<std::wstring, std::wstring, EnvironmentNameLess> environment;
  LPWCH block = GetEnvironmentStringsW();
  if (block == nullptr) return {};
  for (const wchar_t* entry = block; *entry != L'\0';) {
    const wchar_t* separator = entry[0] == L'='
                                   ? std::wcschr(entry + 1, L'=')
                                   : std::wcschr(entry, L'=');
    if (separator != nullptr) {
      environment.emplace(std::wstring(entry, separator),
                           std::wstring(separator + 1));
    }
    entry += std::wcslen(entry) + 1;
  }
  FreeEnvironmentStringsW(block);
  environment[L"PERSONAL_SPACE_LOCAL_API_KEY"] = api_key;

  size_t character_count = 1;
  for (const auto& [name, value] : environment) {
    character_count += name.size() + value.size() + 2;
  }
  std::vector<wchar_t> result;
  result.reserve(character_count);
  for (const auto& [name, value] : environment) {
    result.insert(result.end(), name.begin(), name.end());
    result.push_back(L'=');
    result.insert(result.end(), value.begin(), value.end());
    result.push_back(L'\0');
  }
  result.push_back(L'\0');
  const auto secret = environment.find(L"PERSONAL_SPACE_LOCAL_API_KEY");
  if (secret != environment.end()) {
    SecureZeroMemory(secret->second.data(),
                     secret->second.size() * sizeof(wchar_t));
  }
  return result;
}

flutter::EncodableValue StartBackend(const std::string& api_key) {
  const auto backend = FindBackendDirectory();
  if (backend.empty()) {
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(
             "Could not find backend/target/personal-space-api-v2.jar. Build the "
             "Spring Boot backend with Maven, or start the API manually.")}});
  }
  std::wstring wide_api_key;
  if (!ConvertUtf8ToWide(api_key, &wide_api_key) || wide_api_key.empty()) {
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue("The saved local API key is empty or invalid. "
                                 "Reconnect using PERSONAL_SPACE_LOCAL_API_KEY.")}});
  }
  const std::wstring java = FindJavaExecutable();
  if (java.empty()) {
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue("Java 21 or newer is required to start the backend. Install a JDK/JRE and try again.")}});
  }
  const auto jar = backend / L"target" / L"personal-space-api-v2.jar";
  std::wstring command = L"\"" + java + L"\" -jar \"" + jar.wstring() + L"\"";
  auto environment = MakeBackendEnvironment(wide_api_key);
  std::fill(wide_api_key.begin(), wide_api_key.end(), L'\0');
  if (environment.empty()) {
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue("Could not prepare the backend environment. "
                                 "Restart the app and try again.")}});
  }
  const auto clear_environment = [&environment]() {
    SecureZeroMemory(environment.data(),
                     environment.size() * sizeof(wchar_t));
  };

  STARTUPINFOW startup = {};
  startup.cb = sizeof(startup);
  startup.dwFlags = STARTF_USESHOWWINDOW | STARTF_USESTDHANDLES;
  startup.wShowWindow = SW_HIDE;

  std::vector<wchar_t> local_app_data(32768);
  const DWORD local_app_data_length = GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data.data(),
      static_cast<DWORD>(local_app_data.size()));
  if (local_app_data_length == 0 ||
      local_app_data_length >= local_app_data.size()) {
    clear_environment();
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(
             "Windows could not locate the local application data folder.")}});
  }
  const auto log_directory =
      std::filesystem::path(local_app_data.data()) / L"Personal Space" /
      L"logs";
  if (!CreateDirectoryW(log_directory.parent_path().c_str(), nullptr) &&
      GetLastError() != ERROR_ALREADY_EXISTS) {
    clear_environment();
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(
             "Windows could not create the Personal Space data folder.")}});
  }
  if (!CreateDirectoryW(log_directory.c_str(), nullptr) &&
      GetLastError() != ERROR_ALREADY_EXISTS) {
    clear_environment();
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(
             "Windows could not create the backend log folder.")}});
  }
  const auto log_file = log_directory / L"backend-startup.log";
  SECURITY_ATTRIBUTES security = {};
  security.nLength = sizeof(security);
  security.bInheritHandle = TRUE;
  HANDLE log_handle = CreateFileW(
      log_file.c_str(), FILE_APPEND_DATA,
      FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, &security,
      OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  HANDLE input_handle = CreateFileW(
      L"NUL", GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, &security,
      OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (log_handle == INVALID_HANDLE_VALUE ||
      input_handle == INVALID_HANDLE_VALUE) {
    if (log_handle != INVALID_HANDLE_VALUE) CloseHandle(log_handle);
    if (input_handle != INVALID_HANDLE_VALUE) CloseHandle(input_handle);
    clear_environment();
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(
             "Windows could not open the backend startup log.")}});
  }
  startup.hStdInput = input_handle;
  startup.hStdOutput = log_handle;
  startup.hStdError = log_handle;
  PROCESS_INFORMATION process = {};
  const BOOL created = CreateProcessW(
      java.c_str(), command.data(), nullptr, nullptr, TRUE,
      CREATE_NO_WINDOW | CREATE_UNICODE_ENVIRONMENT | CREATE_NEW_PROCESS_GROUP,
      environment.data(),
      backend.c_str(), &startup, &process);
  CloseHandle(input_handle);
  CloseHandle(log_handle);
  clear_environment();
  if (!created) {
    const DWORD error = GetLastError();
    const std::wstring message =
        L"Could not start the Java backend using " + java +
        L" (Windows error " + std::to_wstring(error) +
        L"). Check the Java installation and backend build.";
    std::string utf8_message;
    ConvertWideToUtf8(message, &utf8_message);
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(utf8_message)}});
  }
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  return flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("started"), flutter::EncodableValue(true)}});
}

std::wstring FindOllamaExecutable() {
  std::vector<wchar_t> buffer(32768);
  const DWORD found =
      SearchPathW(nullptr, L"ollama.exe", nullptr,
                  static_cast<DWORD>(buffer.size()), buffer.data(), nullptr);
  if (found > 0 && found < buffer.size()) {
    return std::wstring(buffer.data(), found);
  }

  std::vector<wchar_t> local_app_data(32768);
  const DWORD length = GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data.data(),
      static_cast<DWORD>(local_app_data.size()));
  if (length > 0 && length < local_app_data.size()) {
    const auto installed =
        std::filesystem::path(local_app_data.data()) / L"Programs" /
        L"Ollama" / L"ollama.exe";
    if (PathExists(installed)) return installed.wstring();

    const auto application =
        std::filesystem::path(local_app_data.data()) / L"Programs" /
        L"Ollama" / L"Ollama App.exe";
    if (PathExists(application)) return application.wstring();
  }

  const std::filesystem::path machine_install =
      L"C:\\Program Files\\Ollama\\ollama.exe";
  return PathExists(machine_install) ? machine_install.wstring() : L"";
}

flutter::EncodableValue StartOllama() {
  const std::wstring executable = FindOllamaExecutable();
  if (executable.empty()) {
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(
             "Ollama is not installed or ollama.exe is not on PATH. Install "
             "Ollama for Windows and try again.")}});
  }

  const std::wstring filename =
      std::filesystem::path(executable).filename().wstring();
  const bool is_server = _wcsicmp(filename.c_str(), L"ollama.exe") == 0;
  std::wstring command = L"\"" + executable + L"\"";
  if (is_server) command += L" serve";
  STARTUPINFOW startup = {};
  startup.cb = sizeof(startup);
  startup.dwFlags = STARTF_USESHOWWINDOW;
  startup.wShowWindow = SW_HIDE;
  PROCESS_INFORMATION process = {};
  if (!CreateProcessW(executable.c_str(), command.data(), nullptr, nullptr,
                      FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &startup,
                      &process)) {
    const DWORD error = GetLastError();
    const std::wstring message =
        L"Could not start Ollama (Windows error " +
        std::to_wstring(error) +
        L"). Start the Ollama application manually and retry.";
    std::string utf8_message;
    ConvertWideToUtf8(message, &utf8_message);
    return flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("error"),
         flutter::EncodableValue(utf8_message)}});
  }
  CloseHandle(process.hThread);
  CloseHandle(process.hProcess);
  return flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("started"), flutter::EncodableValue(true)}});
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool start_hidden)
    : project_(project), start_hidden_(start_hidden) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  credential_channel_ = std::make_unique<
      flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(),
      "com.personalspace/credential_store",
      &flutter::StandardMethodCodec::GetInstance());
  credential_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        const auto* arguments =
            std::get_if<flutter::EncodableMap>(call.arguments());
        if (call.method_name() == "startBackend") {
          const auto* api_key = GetStringArgument(arguments, "apiKey");
          if (api_key == nullptr || api_key->empty()) {
            result->Error("invalid_arguments", "The local API key is missing.");
            return;
          }
          result->Success(StartBackend(*api_key));
          return;
        }

        if (call.method_name() == "startOllama") {
          result->Success(StartOllama());
          return;
        }

        if (call.method_name() == "showNotification") {
          const auto* title = GetStringArgument(arguments, "title");
          const auto* body = GetStringArgument(arguments, "body");
          if (title == nullptr || body == nullptr || title->empty()) {
            result->Error("invalid_arguments",
                          "A system notification title and body are required.");
            return;
          }
          const HRESULT hr = ShowSystemNotification(*title, *body);
          if (FAILED(hr)) {
            result->Error("system_notification_failed",
                          "Windows could not show the system notification. "
                          "Check that Personal Space notifications are enabled.");
          } else {
            result->Success();
          }
          return;
        }

        if (call.method_name() == "closeReminderWakeup") {
          result->Success();
          PostQuitMessage(0);
          return;
        }

        if (call.method_name() == "scheduleReminder" || call.method_name() == "cancelReminder") {
          const auto* id = GetStringArgument(arguments, "id");
          if (id == nullptr || id->empty()) {
            result->Error("invalid_arguments", "A reminder ID is required.");
            return;
          }
          HRESULT hr = S_OK;
          if (call.method_name() == "cancelReminder") {
            hr = CancelReminderTask(*id);
          } else {
            const auto* start = GetStringArgument(arguments, "localStart");
            const auto* recurrence = GetStringArgument(arguments, "recurrence");
            const auto* end = GetStringArgument(arguments, "localEnd");
            int weekday_bit = 127;
            if (arguments != nullptr) {
              const auto found = arguments->find(flutter::EncodableValue("weekdayBit"));
              if (found != arguments->end()) {
                if (const auto* value = std::get_if<int32_t>(&found->second)) weekday_bit = *value;
              }
            }
            if (start == nullptr || recurrence == nullptr) {
              result->Error("invalid_arguments", "Reminder schedule details are missing.");
              return;
            }
            hr = ScheduleReminderTask(*id, *start, *recurrence, weekday_bit, end ? *end : "");
          }
          if (FAILED(hr)) result->Error("reminder_schedule_failed", "Windows could not set up the reminder alarm.");
          else result->Success();
          return;
        }

        if (call.method_name() == "activeWindow") {
          HWND foreground = GetForegroundWindow();
          if (foreground == nullptr) {
            result->Success(flutter::EncodableMap{});
            return;
          }
          wchar_t title_buffer[512] = {};
          GetWindowTextW(foreground, title_buffer, static_cast<int>(sizeof(title_buffer) / sizeof(title_buffer[0])));
          DWORD process_id = 0;
          GetWindowThreadProcessId(foreground, &process_id);
          std::wstring process_name;
          HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id);
          if (process != nullptr) {
            wchar_t path_buffer[1024] = {};
            DWORD path_size = static_cast<DWORD>(sizeof(path_buffer) / sizeof(path_buffer[0]));
            if (QueryFullProcessImageNameW(process, 0, path_buffer, &path_size)) {
              process_name.assign(path_buffer, path_size);
              const size_t slash = process_name.find_last_of(L"\\/");
              if (slash != std::wstring::npos) process_name.erase(0, slash + 1);
            }
            CloseHandle(process);
          }
          std::string title;
          std::string app;
          ConvertWideToUtf8(title_buffer, &title);
          ConvertWideToUtf8(process_name, &app);
          flutter::EncodableMap active_window;
          active_window[flutter::EncodableValue("title")] = flutter::EncodableValue(title);
          active_window[flutter::EncodableValue("app")] = flutter::EncodableValue(app);
          result->Success(active_window);
          return;
        }

        const auto* key = GetStringArgument(arguments, "key");
        if (key == nullptr || key->empty()) {
          result->Error("invalid_arguments", "A credential key is required.");
          return;
        }
        const std::wstring target = CredentialTarget(*key);
        if (target.empty()) {
          result->Error("invalid_arguments", "The credential key is invalid.");
          return;
        }

        if (call.method_name() == "read") {
          PCREDENTIALW credential = nullptr;
          if (!CredReadW(target.c_str(), CRED_TYPE_GENERIC, 0, &credential)) {
            if (GetLastError() == ERROR_NOT_FOUND) {
              result->Success();
            } else {
              result->Error("credential_read_failed",
                            "Windows Credential Manager could not read the "
                            "saved setting.");
            }
            return;
          }
          const auto* blob =
              reinterpret_cast<const wchar_t*>(credential->CredentialBlob);
          const size_t length =
              credential->CredentialBlobSize / sizeof(wchar_t);
          std::string value;
          const bool converted =
              ConvertWideToUtf8(std::wstring(blob, length), &value);
          CredFree(credential);
          if (!converted) {
            result->Error("credential_read_failed",
                          "The saved setting could not be decoded.");
            return;
          }
          result->Success(flutter::EncodableValue(value));
          return;
        }

        if (call.method_name() == "write") {
          const auto* value = GetStringArgument(arguments, "value");
          if (value == nullptr) {
            result->Error("invalid_arguments",
                          "A string credential value is required.");
            return;
          }
          std::wstring wide_value;
          if (!ConvertUtf8ToWide(*value, &wide_value) ||
              wide_value.size() * sizeof(wchar_t) >
                  CRED_MAX_CREDENTIAL_BLOB_SIZE) {
            result->Error("invalid_arguments",
                          "The credential value is invalid or too long.");
            return;
          }
          CREDENTIALW credential = {};
          credential.Type = CRED_TYPE_GENERIC;
          credential.TargetName = const_cast<LPWSTR>(target.c_str());
          credential.CredentialBlob =
              reinterpret_cast<LPBYTE>(wide_value.data());
          credential.CredentialBlobSize =
              static_cast<DWORD>(wide_value.size() * sizeof(wchar_t));
          credential.Persist = CRED_PERSIST_LOCAL_MACHINE;
          credential.UserName = const_cast<LPWSTR>(L"Personal Space");
          if (!CredWriteW(&credential, 0)) {
            result->Error("credential_write_failed",
                          "Windows Credential Manager could not save the "
                          "setting.");
            return;
          }
          result->Success();
          return;
        }

        if (call.method_name() == "delete") {
          if (!CredDeleteW(target.c_str(), CRED_TYPE_GENERIC, 0) &&
              GetLastError() != ERROR_NOT_FOUND) {
            result->Error("credential_delete_failed",
                          "Windows Credential Manager could not remove the "
                          "saved setting.");
            return;
          }
          result->Success();
          return;
        }

        result->NotImplemented();
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!start_hidden_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
