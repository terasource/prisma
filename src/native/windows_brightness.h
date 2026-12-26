#pragma once

#include <windows.h>
#include <wbemidl.h>
#include <wrl/client.h>
#include <QVariantList>

// Laptop panels expose WmiMonitorBrightness instead of the DDC/CI monitor API.
// All COM objects belong to the serial display worker, never to the UI thread.
namespace Backlight {
using Microsoft::WRL::ComPtr;
struct Apartment {
    HRESULT result = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    ~Apartment() { if (SUCCEEDED(result)) CoUninitialize(); }
};
struct String {
    BSTR data;
    explicit String(const wchar_t *value) : data(SysAllocString(value)) {}
    ~String() { SysFreeString(data); }
    operator BSTR() const { return data; }
    Q_DISABLE_COPY(String)
};
struct Value : VARIANT {
    Value() { VariantInit(this); }
    ~Value() { VariantClear(this); }
    Q_DISABLE_COPY(Value)
};

inline bool write(IWbemServices *service, IWbemClassObject *monitor, int percent)
{
    Value path;
    if (FAILED(monitor->Get(L"__PATH", 0, &path, nullptr, nullptr)) || path.vt != VT_BSTR) return false;
    ComPtr<IWbemClassObject> type, parameters, input, output;
    String method(L"WmiSetBrightness");
    if (FAILED(service->GetObject(String(L"WmiMonitorBrightnessMethods"), 0, nullptr, &type, nullptr))
        || FAILED(type->GetMethod(method, 0, &parameters, nullptr))
        || FAILED(parameters->SpawnInstance(0, &input))) return false;
    Value timeout, level;
    timeout.vt = VT_I4;
    timeout.lVal = 0;
    level.vt = VT_UI1;
    level.bVal = static_cast<BYTE>(qBound(1, percent, 100));
    if (FAILED(input->Put(L"Timeout", 0, &timeout, 0)) || FAILED(input->Put(L"Brightness", 0, &level, 0))
        || FAILED(service->ExecMethod(path.bstrVal, method, 0, nullptr, input.Get(), &output, nullptr)) || !output)
        return false;
    Value status;
    return SUCCEEDED(output->Get(L"ReturnValue", 0, &status, nullptr, nullptr))
        && status.vt == VT_I4 && status.lVal == 0;
}

inline QVariantList query(const QString &target = {}, int percent = 0, bool *applied = nullptr)
{
    Apartment apartment;
    if (FAILED(apartment.result)) return {};
    ComPtr<IWbemLocator> locator;
    ComPtr<IWbemServices> service;
    if (FAILED(CoCreateInstance(CLSID_WbemLocator, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&locator)))
        || FAILED(locator->ConnectServer(String(L"ROOT\\WMI"), nullptr, nullptr, nullptr,
                                        WBEM_FLAG_CONNECT_USE_MAX_WAIT, nullptr, nullptr, &service))
        || FAILED(CoSetProxyBlanket(service.Get(), RPC_C_AUTHN_WINNT, RPC_C_AUTHZ_NONE, nullptr,
                                    RPC_C_AUTHN_LEVEL_CALL, RPC_C_IMP_LEVEL_IMPERSONATE, nullptr, EOAC_NONE))) return {};
    ComPtr<IEnumWbemClassObject> rows;
    String queryText(target.isEmpty() ? L"SELECT * FROM WmiMonitorBrightness WHERE Active = TRUE"
                                      : L"SELECT * FROM WmiMonitorBrightnessMethods WHERE Active = TRUE");
    if (FAILED(service->ExecQuery(String(L"WQL"), queryText, WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY,
                                  nullptr, &rows))) return {};
    QVariantList result;
    for (;;) {
        ComPtr<IWbemClassObject> row;
        ULONG count = 0;
        if (rows->Next(1000, 1, &row, &count) != WBEM_S_NO_ERROR || count != 1) break;
        Value name;
        if (FAILED(row->Get(L"InstanceName", 0, &name, nullptr, nullptr)) || name.vt != VT_BSTR) continue;
        const auto id = "wmi:" + QString::fromWCharArray(name.bstrVal);
        if (!target.isEmpty()) {
            if (id != target) continue;
            if (applied) *applied = write(service.Get(), row.Get(), percent);
            break;
        }
        Value level;
        if (FAILED(row->Get(L"CurrentBrightness", 0, &level, nullptr, nullptr)) || level.vt != VT_UI1 || level.bVal > 100)
            continue;
        QVariantList steps;
        Value supported;
        if (SUCCEEDED(row->Get(L"Level", 0, &supported, nullptr, nullptr)) && supported.vt == (VT_ARRAY | VT_UI1)
            && supported.parray && SafeArrayGetDim(supported.parray) == 1) {
            LONG first = 0, last = 0;
            if (SUCCEEDED(SafeArrayGetLBound(supported.parray, 1, &first))
                && SUCCEEDED(SafeArrayGetUBound(supported.parray, 1, &last)) && first == 0 && last <= 255) {
                for (LONG i = 0; i <= last; ++i) {
                    BYTE step = 0;
                    if (SUCCEEDED(SafeArrayGetElement(supported.parray, &i, &step)) && step && step <= 100)
                        steps.append(int(step));
                }
            }
        }
        result.append(QVariantMap{{"id", id}, {"internal", true}, {"method", "WMI"},
                                  {"steps", steps}, {"value", int(level.bVal)}});
    }
    return result;
}
}
