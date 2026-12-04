#define UNICODE
#define _UNICODE
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#define INITGUID
#include <windows.h>
#include <objbase.h>
#include <commctrl.h>
#include <commdlg.h>
#include <winspool.h>
#include <compstui.h>
#include <prsht.h>
#include <winddiui.h>
#include <msxml6.h>
#include <printoem.h>
#include <prdrvcom.h>
#include <prcomoem.h>
#include <oleauto.h>
#include <strsafe.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cwchar>
#include <new>
#include <string>
#include "resource.h"

#pragma comment(lib, "comctl32.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "oleaut32.lib")
#pragma comment(lib, "uuid.lib")
#pragma comment(lib, "winspool.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "msxml6.lib")

namespace {
constexpr DWORD kSignature = 0x41434F48; // HOCA
constexpr DWORD kVersion = 1;
constexpr int kDefaultWidthMm = 630;
constexpr int kDefaultLengthMm = 1000;
constexpr int kMinWidthMm = 30;
constexpr int kMaxWidthMm = 630;
constexpr int kMinLengthMm = 30;
constexpr int kMaxLengthMm = 4980;
constexpr int kMaxMarginMm = 100;
constexpr int kMaxOffsetMm = 1000;
constexpr wchar_t kPrivateNamespace[] = L"https://ashkghalam.ir/printschema/hc630/1";
constexpr wchar_t kPrivateFeature[] = L"h:HC630Settings";
constexpr wchar_t kPsfNamespace[] = L"http://schemas.microsoft.com/windows/2003/08/printing/printschemaframework";
constexpr wchar_t kPskNamespace[] = L"http://schemas.microsoft.com/windows/2003/08/printing/printschemakeywords";

HINSTANCE g_instance = nullptr;
volatile LONG g_objectCount = 0;
volatile LONG g_serverLocks = 0;
HBRUSH g_whiteBrush = nullptr;
HBRUSH g_navyBrush = nullptr;
HBRUSH g_editBrush = nullptr;

struct HOSACO_PRIVATE_DEVMODE {
    OEM_DMEXTRAHEADER header;
    DWORD mediaWidthMm;
    DWORD mediaLengthMm;
    DWORD marginMm;
    LONG offsetXmm;
    LONG offsetYmm;
    DWORD rotationDegrees; // 0 or 90
    DWORD placementMode;   // 0=start edge, 1=center, 2=fit to sheet
    DWORD materialProfile; // 0=general, 1=vinyl, 2=paper, 3=heat transfer, 4=other
    DWORD mirrorWidth;
};

enum class HOSACO_PAGE_KIND { Paper, Layout, Advanced };

struct PAGE_CONTEXT {
    HOSACO_PRIVATE_DEVMODE* settings;
    PDEVMODE publicSettings;
    bool persian;
    HOSACO_PAGE_KIND kind;
};

void EnsureBrushes() {
    if (!g_whiteBrush) g_whiteBrush = CreateSolidBrush(RGB(255,255,255));
    if (!g_navyBrush) g_navyBrush = CreateSolidBrush(RGB(19, 41, 67));
    if (!g_editBrush) g_editBrush = CreateSolidBrush(RGB(247,250,253));
}

void SetDefaults(HOSACO_PRIVATE_DEVMODE& s) {
    ZeroMemory(&s, sizeof(s));
    s.header.dwSize = sizeof(s);
    s.header.dwSignature = kSignature;
    s.header.dwVersion = kVersion;
    s.mediaWidthMm = kDefaultWidthMm;
    s.mediaLengthMm = kDefaultLengthMm;
    s.marginMm = 0; // the media origin is the HC-630 head-stop/reference edge
    s.offsetXmm = 0;
    s.offsetYmm = 0;
    s.rotationDegrees = 0;
    s.placementMode = 0;
    s.materialProfile = 0;
    s.mirrorWidth = 1;
}

bool ValidateSettings(const HOSACO_PRIVATE_DEVMODE& s) {
    return s.header.dwSignature == kSignature &&
           s.mediaWidthMm >= kMinWidthMm && s.mediaWidthMm <= kMaxWidthMm &&
           s.mediaLengthMm >= kMinLengthMm && s.mediaLengthMm <= kMaxLengthMm &&
           s.marginMm <= kMaxMarginMm &&
           s.offsetXmm >= -kMaxOffsetMm && s.offsetXmm <= kMaxOffsetMm &&
           s.offsetYmm >= -kMaxOffsetMm && s.offsetYmm <= kMaxOffsetMm &&
           (s.rotationDegrees == 0 || s.rotationDegrees == 90) &&
           s.placementMode <= 2 && s.materialProfile <= 4 &&
           s.mirrorWidth <= 1;
}

void CopySettings(HOSACO_PRIVATE_DEVMODE* destination, const HOSACO_PRIVATE_DEVMODE* source) {
    if (!destination) return;
    if (source && source->header.dwSignature == kSignature && ValidateSettings(*source)) {
        *destination = *source;
        destination->header.dwSize = sizeof(*destination);
        destination->header.dwVersion = kVersion;
    } else {
        SetDefaults(*destination);
    }
}

std::wstring ReadElementText(IXMLDOMNode* node) {
    if (!node) return {};
    BSTR text = nullptr;
    if (FAILED(node->get_text(&text)) || !text) return {};
    std::wstring result(text, SysStringLen(text));
    SysFreeString(text);
    return result;
}

std::wstring ReadElementAttribute(IXMLDOMElement* element, const wchar_t* name) {
    if (!element) return {};
    VARIANT value;
    VariantInit(&value);
    BSTR attributeName = SysAllocString(name);
    if (!attributeName) return {};
    HRESULT hr = element->getAttribute(attributeName, &value);
    SysFreeString(attributeName);
    if (FAILED(hr) || value.vt == VT_EMPTY || value.vt == VT_NULL) {
        VariantClear(&value);
        return {};
    }
    VARIANT converted;
    VariantInit(&converted);
    std::wstring result;
    if (SUCCEEDED(VariantChangeType(&converted, &value, 0, VT_BSTR)) && converted.bstrVal)
        result.assign(converted.bstrVal, SysStringLen(converted.bstrVal));
    VariantClear(&converted);
    VariantClear(&value);
    return result;
}

std::wstring LocalKeyword(const std::wstring& name) {
    const auto colon = name.find_last_of(L':');
    return colon == std::wstring::npos ? name : name.substr(colon + 1);
}

IXMLDOMElement* FindFeature(IXMLDOMDocument2* document, const wchar_t* featureName) {
    if (!document) return nullptr;
    BSTR tag = SysAllocString(L"psf:Feature");
    if (!tag) return nullptr;
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = document->getElementsByTagName(tag, &list);
    SysFreeString(tag);
    if (FAILED(hr) || !list) return nullptr;
    long count = 0;
    list->get_length(&count);
    IXMLDOMElement* found = nullptr;
    for (long i = 0; i < count && !found; ++i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), featureName) == 0) {
                found = element;
            } else {
                element->Release();
            }
        }
        node->Release();
    }
    list->Release();
    return found;
}

void RemoveFeature(IXMLDOMDocument2* document, const wchar_t* featureName) {
    IXMLDOMElement* element = FindFeature(document, featureName);
    if (!element) return;
    IXMLDOMNode* parent = nullptr;
    if (SUCCEEDED(element->get_parentNode(&parent)) && parent) {
        IXMLDOMNode* removed = nullptr;
        parent->removeChild(element, &removed);
        if (removed) removed->Release();
        parent->Release();
    }
    element->Release();
}

HRESULT CreateElement(IXMLDOMDocument2* document, const wchar_t* name, const wchar_t* attribute,
                      const wchar_t* attributeValue, const wchar_t* text, IXMLDOMElement** output) {
    if (!document || !output) return E_POINTER;
    *output = nullptr;
    BSTR elementName = SysAllocString(name);
    if (!elementName) return E_OUTOFMEMORY;
    HRESULT hr = document->createElement(elementName, output);
    SysFreeString(elementName);
    if (FAILED(hr) || !*output) return FAILED(hr) ? hr : E_FAIL;
    if (attribute && attributeValue) {
        BSTR attr = SysAllocString(attribute);
        BSTR value = SysAllocString(attributeValue);
        if (!attr || !value) {
            if (attr) SysFreeString(attr);
            if (value) SysFreeString(value);
            (*output)->Release();
            *output = nullptr;
            return E_OUTOFMEMORY;
        }
        VARIANT v;
        VariantInit(&v);
        v.vt = VT_BSTR;
        v.bstrVal = value;
        hr = (*output)->setAttribute(attr, v);
        SysFreeString(attr);
        VariantClear(&v);
        if (FAILED(hr)) {
            (*output)->Release();
            *output = nullptr;
            return hr;
        }
    }
    if (text) {
        BSTR value = SysAllocString(text);
        if (!value) {
            (*output)->Release();
            *output = nullptr;
            return E_OUTOFMEMORY;
        }
        hr = (*output)->put_text(value);
        SysFreeString(value);
        if (FAILED(hr)) {
            (*output)->Release();
            *output = nullptr;
            return hr;
        }
    }
    return S_OK;
}

HRESULT AppendChild(IXMLDOMNode* parent, IXMLDOMNode* child) {
    if (!parent || !child) return E_POINTER;
    IXMLDOMNode* appended = nullptr;
    HRESULT hr = parent->appendChild(child, &appended);
    if (appended) appended->Release();
    return hr;
}

HRESULT AppendScoredProperty(IXMLDOMDocument2* document, IXMLDOMNode* parent,
                             const wchar_t* name, const std::wstring& value) {
    IXMLDOMElement* property = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ScoredProperty", L"name", name, nullptr, &property);
    if (FAILED(hr)) return hr;
    IXMLDOMElement* val = nullptr;
    hr = CreateElement(document, L"psf:Value", nullptr, nullptr, value.c_str(), &val);
    if (SUCCEEDED(hr)) hr = AppendChild(property, val);
    if (val) val->Release();
    if (SUCCEEDED(hr)) hr = AppendChild(parent, property);
    property->Release();
    return hr;
}

HRESULT SetPrivateTicketFeature(IXMLDOMDocument2* document, const HOSACO_PRIVATE_DEVMODE& s) {
    if (!document) return E_POINTER;
    IXMLDOMElement* root = nullptr;
    HRESULT hr = document->get_documentElement(&root);
    if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;

    BSTR nsAttr = SysAllocString(L"xmlns:h");
    VARIANT nsValue;
    VariantInit(&nsValue);
    nsValue.vt = VT_BSTR;
    nsValue.bstrVal = SysAllocString(kPrivateNamespace);
    if (nsAttr && nsValue.bstrVal) root->setAttribute(nsAttr, nsValue);
    if (nsAttr) SysFreeString(nsAttr);
    VariantClear(&nsValue);

    RemoveFeature(document, kPrivateFeature);
    IXMLDOMElement* feature = nullptr;
    hr = CreateElement(document, L"psf:Feature", L"name", kPrivateFeature, nullptr, &feature);
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:MediaWidthMm", std::to_wstring(s.mediaWidthMm));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:MediaLengthMm", std::to_wstring(s.mediaLengthMm));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:MarginMm", std::to_wstring(s.marginMm));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:OffsetXmm", std::to_wstring(s.offsetXmm));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:OffsetYmm", std::to_wstring(s.offsetYmm));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:RotationDegrees", std::to_wstring(s.rotationDegrees));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:PlacementMode", std::to_wstring(s.placementMode));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:MaterialProfile", std::to_wstring(s.materialProfile));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, feature, L"h:MirrorWidth", std::to_wstring(s.mirrorWidth));
    if (SUCCEEDED(hr)) hr = AppendChild(root, feature);
    if (feature) feature->Release();
    root->Release();
    return hr;
}

bool ReadPrivateTicketFeature(IXMLDOMDocument2* document, HOSACO_PRIVATE_DEVMODE& s) {
    IXMLDOMElement* feature = FindFeature(document, kPrivateFeature);
    if (!feature) return false;
    BSTR tag = SysAllocString(L"psf:ScoredProperty");
    IXMLDOMNodeList* properties = nullptr;
    HRESULT hr = tag ? feature->getElementsByTagName(tag, &properties) : E_OUTOFMEMORY;
    if (tag) SysFreeString(tag);
    if (FAILED(hr) || !properties) {
        feature->Release();
        return false;
    }
    long count = 0;
    properties->get_length(&count);
    for (long i = 0; i < count; ++i) {
        IXMLDOMNode* propertyNode = nullptr;
        if (FAILED(properties->get_item(i, &propertyNode)) || !propertyNode) continue;
        IXMLDOMElement* property = nullptr;
        if (SUCCEEDED(propertyNode->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&property))) && property) {
            const std::wstring key = LocalKeyword(ReadElementAttribute(property, L"name"));
            BSTR valueTag = SysAllocString(L"psf:Value");
            IXMLDOMNodeList* values = nullptr;
            if (valueTag) property->getElementsByTagName(valueTag, &values);
            if (valueTag) SysFreeString(valueTag);
            if (values) {
                IXMLDOMNode* valueNode = nullptr;
                if (SUCCEEDED(values->get_item(0, &valueNode)) && valueNode) {
                    const std::wstring value = ReadElementText(valueNode);
                    const long parsed = wcstol(value.c_str(), nullptr, 10);
                    if (key == L"MediaWidthMm") s.mediaWidthMm = static_cast<DWORD>(std::max<long>(0, parsed));
                    else if (key == L"MediaLengthMm") s.mediaLengthMm = static_cast<DWORD>(std::max<long>(0, parsed));
                    else if (key == L"MarginMm") s.marginMm = static_cast<DWORD>(std::max<long>(0, parsed));
                    else if (key == L"OffsetXmm") s.offsetXmm = static_cast<LONG>(parsed);
                    else if (key == L"OffsetYmm") s.offsetYmm = static_cast<LONG>(parsed);
                    else if (key == L"RotationDegrees") s.rotationDegrees = static_cast<DWORD>(std::max<long>(0, parsed));
                    else if (key == L"PlacementMode") s.placementMode = static_cast<DWORD>(std::max<long>(0, parsed));
                    else if (key == L"MaterialProfile") s.materialProfile = static_cast<DWORD>(std::max<long>(0, parsed));
                    else if (key == L"MirrorWidth") s.mirrorWidth = parsed ? 1u : 0u;
                    valueNode->Release();
                }
                values->Release();
            }
            property->Release();
        }
        propertyNode->Release();
    }
    properties->Release();
    feature->Release();
    return ValidateSettings(s);
}

HRESULT AppendCustomMediaOption(IXMLDOMDocument2* document, IXMLDOMElement* feature,
                                DWORD widthMm, DWORD lengthMm) {
    if (!document || !feature) return E_POINTER;
    IXMLDOMElement* option = nullptr;
    HRESULT hr = CreateElement(document, L"psf:Option", L"name", L"psk:CustomMediaSize", nullptr, &option);
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, option, L"psk:MediaSizeWidth", std::to_wstring(widthMm * 1000));
    if (SUCCEEDED(hr)) hr = AppendScoredProperty(document, option, L"psk:MediaSizeHeight", std::to_wstring(lengthMm * 1000));
    if (SUCCEEDED(hr)) hr = AppendChild(feature, option);
    if (option) option->Release();
    return hr;
}

HRESULT EnsureCustomMediaCapability(IXMLDOMDocument2* capabilities, DWORD widthMm, DWORD lengthMm) {
    if (!capabilities) return E_POINTER;
    BSTR tag = SysAllocString(L"psf:Feature");
    IXMLDOMNodeList* features = nullptr;
    HRESULT hr = tag ? capabilities->getElementsByTagName(tag, &features) : E_OUTOFMEMORY;
    if (tag) SysFreeString(tag);
    IXMLDOMElement* pageFeature = nullptr;
    if (SUCCEEDED(hr) && features) {
        long count = 0;
        features->get_length(&count);
        for (long i = 0; i < count && !pageFeature; ++i) {
            IXMLDOMNode* node = nullptr;
            if (SUCCEEDED(features->get_item(i, &node)) && node) {
                IXMLDOMElement* element = nullptr;
                if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
                    if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), L"psk:PageMediaSize") == 0)
                        pageFeature = element;
                    else
                        element->Release();
                }
                node->Release();
            }
        }
    }
    if (features) features->Release();
    if (!pageFeature) {
        IXMLDOMElement* root = nullptr;
        hr = capabilities->get_documentElement(&root);
        if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;
        hr = CreateElement(capabilities, L"psf:Feature", L"name", L"psk:PageMediaSize", nullptr, &pageFeature);
        if (SUCCEEDED(hr)) hr = AppendChild(root, pageFeature);
        root->Release();
    }
    if (SUCCEEDED(hr) && pageFeature) {
        // Keep Unidrv's standard media options and add a job-specific custom option.
        hr = AppendCustomMediaOption(capabilities, pageFeature, widthMm, lengthMm);
    }
    if (pageFeature) pageFeature->Release();
    return hr;
}

HRESULT RemoveParameterInit(IXMLDOMDocument2* document, const wchar_t* parameterName) {
    BSTR tag = SysAllocString(L"psf:ParameterInit");
    if (!tag) return E_OUTOFMEMORY;
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = document->getElementsByTagName(tag, &list);
    SysFreeString(tag);
    if (FAILED(hr) || !list) return FAILED(hr) ? hr : E_FAIL;
    long count = 0;
    list->get_length(&count);
    for (long i = count - 1; i >= 0; --i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), parameterName) == 0) {
                IXMLDOMNode* parent = nullptr;
                if (SUCCEEDED(element->get_parentNode(&parent)) && parent) {
                    IXMLDOMNode* removed = nullptr;
                    parent->removeChild(element, &removed);
                    if (removed) removed->Release();
                    parent->Release();
                }
            }
            element->Release();
        }
        node->Release();
    }
    list->Release();
    return S_OK;
}

HRESULT AppendParameterInit(IXMLDOMDocument2* document, IXMLDOMNode* root,
                            const wchar_t* name, DWORD microns) {
    IXMLDOMElement* init = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ParameterInit", L"name", name, nullptr, &init);
    if (SUCCEEDED(hr)) {
        const std::wstring numeric = std::to_wstring(microns);
        IXMLDOMElement* value = nullptr;
        hr = CreateElement(document, L"psf:Value", L"xsi:type", L"xsd:integer", numeric.c_str(), &value);
        if (SUCCEEDED(hr)) hr = AppendChild(init, value);
        if (value) value->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(root, init);
    }
    if (init) init->Release();
    return hr;
}

HRESULT AppendParameterReference(IXMLDOMDocument2* document, IXMLDOMNode* parent,
                                 const wchar_t* scoredName, const wchar_t* parameterName) {
    IXMLDOMElement* scored = nullptr;
    HRESULT hr = CreateElement(document, L"psf:ScoredProperty", L"name", scoredName, nullptr, &scored);
    if (SUCCEEDED(hr)) {
        IXMLDOMElement* reference = nullptr;
        hr = CreateElement(document, L"psf:ParameterRef", L"name", parameterName, nullptr, &reference);
        if (SUCCEEDED(hr)) hr = AppendChild(scored, reference);
        if (reference) reference->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(parent, scored);
    }
    if (scored) scored->Release();
    return hr;
}

HRESULT SetPageMediaSizeTicket(IXMLDOMDocument2* document, const HOSACO_PRIVATE_DEVMODE& settings) {
    if (!document) return E_POINTER;
    IXMLDOMElement* root = nullptr;
    HRESULT hr = document->get_documentElement(&root);
    if (FAILED(hr) || !root) return FAILED(hr) ? hr : E_INVALIDARG;

    RemoveFeature(document, L"psk:PageMediaSize");
    hr = RemoveParameterInit(document, L"psk:PageMediaSizeMediaSizeWidth");
    if (SUCCEEDED(hr)) hr = RemoveParameterInit(document, L"psk:PageMediaSizeMediaSizeHeight");
    if (SUCCEEDED(hr)) hr = AppendParameterInit(document, root,
        L"psk:PageMediaSizeMediaSizeWidth", settings.mediaWidthMm * 1000);
    if (SUCCEEDED(hr)) hr = AppendParameterInit(document, root,
        L"psk:PageMediaSizeMediaSizeHeight", settings.mediaLengthMm * 1000);

    IXMLDOMElement* feature = nullptr;
    if (SUCCEEDED(hr)) hr = CreateElement(document, L"psf:Feature", L"name",
        L"psk:PageMediaSize", nullptr, &feature);
    if (SUCCEEDED(hr) && feature) {
        IXMLDOMElement* option = nullptr;
        hr = CreateElement(document, L"psf:Option", L"name",
            L"psk:CustomMediaSize", nullptr, &option);
        if (SUCCEEDED(hr) && option) {
            BSTR attribute = SysAllocString(L"constrained");
            VARIANT value;
            VariantInit(&value);
            value.vt = VT_BSTR;
            value.bstrVal = SysAllocString(L"psk:None");
            if (attribute && value.bstrVal) option->setAttribute(attribute, value);
            if (attribute) SysFreeString(attribute);
            VariantClear(&value);
            hr = AppendParameterReference(document, option, L"psk:MediaSizeWidth",
                L"psk:PageMediaSizeMediaSizeWidth");
            if (SUCCEEDED(hr)) hr = AppendParameterReference(document, option, L"psk:MediaSizeHeight",
                L"psk:PageMediaSizeMediaSizeHeight");
            if (SUCCEEDED(hr)) hr = AppendChild(feature, option);
        }
        if (option) option->Release();
        if (SUCCEEDED(hr)) hr = AppendChild(root, feature);
    }
    if (feature) feature->Release();
    root->Release();
    return hr;
}

bool ReadParameterInit(IXMLDOMDocument2* document, const wchar_t* parameterName, DWORD& microns) {
    if (!document) return false;
    BSTR tag = SysAllocString(L"psf:ParameterInit");
    IXMLDOMNodeList* list = nullptr;
    HRESULT hr = tag ? document->getElementsByTagName(tag, &list) : E_OUTOFMEMORY;
    if (tag) SysFreeString(tag);
    if (FAILED(hr) || !list) return false;
    long count = 0;
    list->get_length(&count);
    bool found = false;
    for (long i = 0; i < count && !found; ++i) {
        IXMLDOMNode* node = nullptr;
        if (FAILED(list->get_item(i, &node)) || !node) continue;
        IXMLDOMElement* element = nullptr;
        if (SUCCEEDED(node->QueryInterface(IID_IXMLDOMElement, reinterpret_cast<void**>(&element))) && element) {
            if (_wcsicmp(ReadElementAttribute(element, L"name").c_str(), parameterName) == 0) {
                BSTR valueTag = SysAllocString(L"psf:Value");
                IXMLDOMNodeList* values = nullptr;
                if (valueTag) element->getElementsByTagName(valueTag, &values);
                if (valueTag) SysFreeString(valueTag);
                if (values) {
                    IXMLDOMNode* valueNode = nullptr;
                    if (SUCCEEDED(values->get_item(0, &valueNode)) && valueNode) {
                        const std::wstring text = ReadElementText(valueNode);
                        wchar_t* end = nullptr;
                        const unsigned long long parsed = _wcstoui64(text.c_str(), &end, 10);
                        if (end != text.c_str() && end && *end == L'\0' &&
                            parsed >= 30000 && parsed <= 4980000) {
                            microns = static_cast<DWORD>(parsed);
                            found = true;
                        }
                        valueNode->Release();
                    }
                    values->Release();
                }
            }
            element->Release();
        }
        node->Release();
    }
    list->Release();
    return found;
}

bool ParseTicketMediaSize(IXMLDOMDocument2* document, DWORD& widthMm, DWORD& lengthMm) {
    DWORD widthMicrons = 0, lengthMicrons = 0;
    if (!ReadParameterInit(document, L"psk:PageMediaSizeMediaSizeWidth", widthMicrons) ||
        !ReadParameterInit(document, L"psk:PageMediaSizeMediaSizeHeight", lengthMicrons))
        return false;
    widthMm = (widthMicrons + 500) / 1000;
    lengthMm = (lengthMicrons + 500) / 1000;
    return widthMm >= 30 && widthMm <= 630 && lengthMm >= 30 && lengthMm <= 4980;
}

bool ParseInteger(HWND dialog, int id, LONG& value, bool signedValue = false) {
    BOOL translated = FALSE;
    const UINT number = GetDlgItemInt(dialog, id, &translated, signedValue ? TRUE : FALSE);
    if (!translated) return false;
    value = signedValue ? static_cast<SHORT>(number) : static_cast<LONG>(number);
    return true;
}

void SetControlText(HWND dialog, int id, const wchar_t* text) {
    HWND control = GetDlgItem(dialog, id);
    if (control) SetWindowTextW(control, text);
}

void UpdateLanguage(HWND dialog, bool persian, HOSACO_PAGE_KIND kind) {
    SetControlText(dialog, IDC_BRAND, persian
        ? L"HOSACO HC-630  |  تنظیمات چاپگر"
        : L"HOSACO HC-630  |  PRINT PROPERTIES");

    if (kind == HOSACO_PAGE_KIND::Paper) {
        SetControlText(dialog, IDC_MEDIA_HEADER, persian ? L"کاغذ و کیفیت" : L"PAPER / QUALITY");
        SetControlText(dialog, IDC_WIDTH_LABEL, persian ? L"عرض کاغذ (X) · میلی‌متر" : L"Paper width (X) · mm");
        SetControlText(dialog, IDC_LENGTH_LABEL, persian ? L"طول تغذیه (Y) · میلی‌متر" : L"Feed length (Y) · mm");
        SetControlText(dialog, IDC_MATERIAL_LABEL, persian ? L"پروفایل متریال" : L"Material profile");
        SetControlText(dialog, IDC_MIRROR, persian ? L"خروجی آینه‌ای" : L"Mirror output");
        SetControlText(dialog, IDC_PREVIEW_TITLE, persian ? L"پیش‌نمایش ابعاد کاغذ" : L"PAPER SIZE PREVIEW");
        SetControlText(dialog, IDC_PREVIEW_NOTE, persian
            ? L"ابعاد سفارشی فقط برای همین سند اعمال می‌شوند و به فرم‌های دائمی Windows اضافه نمی‌شوند."
            : L"Custom dimensions apply to this document only. They are not added to permanent Windows Forms.");
    } else if (kind == HOSACO_PAGE_KIND::Layout) {
        SetControlText(dialog, IDC_MEDIA_HEADER, persian ? L"چیدمان و جایگذاری" : L"LAYOUT & PLACEMENT");
        SetControlText(dialog, IDC_MARGIN_LABEL, persian ? L"حاشیهٔ ایمنی · میلی‌متر" : L"Safety margin · mm");
        SetControlText(dialog, IDC_XOFFSET_LABEL, persian ? L"جابجایی افقی X · میلی‌متر" : L"Horizontal offset X · mm");
        SetControlText(dialog, IDC_YOFFSET_LABEL, persian ? L"جابجایی طولی Y · میلی‌متر" : L"Feed offset Y · mm");
        SetControlText(dialog, IDC_ROTATION_LABEL, persian ? L"چرخش طرح" : L"Artwork rotation");
        SetControlText(dialog, IDC_PLACEMENT_LABEL, persian ? L"جایگذاری" : L"Placement");
        SetControlText(dialog, IDC_PREVIEW_NOTE, persian
            ? L"تنظیمات چیدمان همراه همین کار چاپ ذخیره و اعمال می‌شوند."
            : L"Layout and placement values are stored with this print job.");
    } else {
        SetControlText(dialog, IDC_TOOL_HEADER, persian ? L"تنظیمات پیشرفتهٔ دستگاه" : L"ADVANCED DEVICE SETTINGS");
        SetControlText(dialog, IDC_SPEED_LABEL, persian ? L"سرعت برش" : L"Cutting speed");
        SetControlText(dialog, IDC_FORCE_LABEL, persian ? L"فشار / نیروی ابزار" : L"Tool pressure / force");
        SetControlText(dialog, IDC_PROTOCOL_NOTE, persian
            ? L"این کنترل‌ها تا تأیید فرمان دستگاه، واحدها و محدودهٔ ایمن غیرفعال می‌مانند."
            : L"These controls remain disabled until the HC-630 command, units and safe operating range are verified.");
    }
    SetControlText(dialog, IDC_LANGUAGE, persian ? L"English" : L"فارسی");
}

void FillCombo(HWND dialog, int id, const wchar_t* const* values, int count, int selected) {
    HWND combo = GetDlgItem(dialog, id);
    if (!combo) return;
    SendMessageW(combo, CB_RESETCONTENT, 0, 0);
    for (int i = 0; i < count; ++i) SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(values[i]));
    SendMessageW(combo, CB_SETCURSEL, selected, 0);
}

void DrawPreview(const DRAWITEMSTRUCT* item, HWND dialog) {
    if (!item || !item->hDC) return;
    HDC dc = item->hDC;
    RECT r = item->rcItem;
    FillRect(dc, &r, g_whiteBrush ? g_whiteBrush : GetSysColorBrush(COLOR_WINDOW));
    SetBkMode(dc, TRANSPARENT);
    SetTextColor(dc, RGB(39, 55, 73));
    LONG width = GetDlgItemInt(dialog, IDC_WIDTH, nullptr, FALSE);
    LONG length = GetDlgItemInt(dialog, IDC_LENGTH, nullptr, FALSE);
    LONG margin = GetDlgItemInt(dialog, IDC_MARGIN, nullptr, FALSE);
    LONG xOffset = static_cast<SHORT>(GetDlgItemInt(dialog, IDC_XOFFSET, nullptr, TRUE));
    LONG yOffset = static_cast<SHORT>(GetDlgItemInt(dialog, IDC_YOFFSET, nullptr, TRUE));
    if (width < 30 || width > 630) width = 630;
    if (length < 30 || length > 4980) length = 1000;
    if (margin > 100) margin = 0;

    RECT canvas = r;
    InflateRect(&canvas, -12, -12);
    const double ratio = static_cast<double>(width) / static_cast<double>(length);
    int paperHeight = (std::max)(60, static_cast<int>(canvas.bottom - canvas.top - 34));
    int paperWidth = static_cast<int>(paperHeight * ratio);
    const int maxWidth = (std::max)(80, static_cast<int>(canvas.right - canvas.left - 28));
    if (paperWidth > maxWidth) {
        paperWidth = maxWidth;
        paperHeight = static_cast<int>(paperWidth / ratio);
    }
    RECT paper{canvas.left + (canvas.right - canvas.left - paperWidth) / 2,
               canvas.top + 6,
               canvas.left + (canvas.right - canvas.left - paperWidth) / 2 + paperWidth,
               canvas.top + 6 + paperHeight};
    HBRUSH paperBrush = CreateSolidBrush(RGB(250, 252, 255));
    HPEN edgePen = CreatePen(PS_SOLID, 1, RGB(85, 135, 184));
    HGDIOBJ oldBrush = SelectObject(dc, paperBrush);
    HGDIOBJ oldPen = SelectObject(dc, edgePen);
    Rectangle(dc, paper.left, paper.top, paper.right, paper.bottom);
    const double sx = paperWidth / static_cast<double>(width);
    const double sy = paperHeight / static_cast<double>(length);
    RECT safe{paper.left + static_cast<int>(margin * sx),
              paper.top + static_cast<int>(margin * sy),
              paper.right - static_cast<int>(margin * sx),
              paper.bottom - static_cast<int>(margin * sy)};
    HPEN safePen = CreatePen(PS_DASH, 1, RGB(56, 151, 113));
    SelectObject(dc, GetStockObject(HOLLOW_BRUSH));
    SelectObject(dc, safePen);
    Rectangle(dc, safe.left, safe.top, safe.right, safe.bottom);
    const int originX = (std::clamp)(safe.left + static_cast<int>(xOffset * sx), paper.left, paper.right);
    const int originY = (std::clamp)(safe.top + static_cast<int>(yOffset * sy), paper.top, paper.bottom);
    HPEN originPen = CreatePen(PS_SOLID, 2, RGB(226, 105, 83));
    SelectObject(dc, originPen);
    MoveToEx(dc, originX - 6, originY, nullptr); LineTo(dc, originX + 7, originY);
    MoveToEx(dc, originX, originY - 6, nullptr); LineTo(dc, originX, originY + 7);
    SetTextColor(dc, RGB(35, 105, 167));
    wchar_t dimension[80]{};
    StringCchPrintfW(dimension, _countof(dimension), L"%ld × %ld mm", width, length);
    DrawTextW(dc, dimension, -1, &canvas, DT_CENTER | DT_BOTTOM | DT_SINGLELINE);
    SelectObject(dc, oldPen);
    SelectObject(dc, oldBrush);
    DeleteObject(originPen);
    DeleteObject(safePen);
    DeleteObject(edgePen);
    DeleteObject(paperBrush);
}

bool ReadSettingsFromDialog(HWND dialog, HOSACO_PRIVATE_DEVMODE& s, HOSACO_PAGE_KIND kind) {
    if (kind == HOSACO_PAGE_KIND::Paper) {
        LONG width = 0, length = 0;
        if (!ParseInteger(dialog, IDC_WIDTH, width) || !ParseInteger(dialog, IDC_LENGTH, length))
            return false;
        const LRESULT material = SendDlgItemMessageW(dialog, IDC_MATERIAL, CB_GETCURSEL, 0, 0);
        if (material < 0) return false;
        s.mediaWidthMm = static_cast<DWORD>(width);
        s.mediaLengthMm = static_cast<DWORD>(length);
        s.materialProfile = static_cast<DWORD>(material);
        s.mirrorWidth = IsDlgButtonChecked(dialog, IDC_MIRROR) == BST_CHECKED ? 1u : 0u;
    } else if (kind == HOSACO_PAGE_KIND::Layout) {
        LONG margin = 0, offsetX = 0, offsetY = 0;
        if (!ParseInteger(dialog, IDC_MARGIN, margin) ||
            !ParseInteger(dialog, IDC_XOFFSET, offsetX, true) ||
            !ParseInteger(dialog, IDC_YOFFSET, offsetY, true))
            return false;
        const LRESULT rotation = SendDlgItemMessageW(dialog, IDC_ROTATION, CB_GETCURSEL, 0, 0);
        const LRESULT placement = SendDlgItemMessageW(dialog, IDC_PLACEMENT, CB_GETCURSEL, 0, 0);
        if (rotation < 0 || placement < 0 || placement > 2) return false;
        s.marginMm = static_cast<DWORD>(margin);
        s.offsetXmm = offsetX;
        s.offsetYmm = offsetY;
        s.rotationDegrees = rotation == 1 ? 90u : 0u;
        s.placementMode = static_cast<DWORD>(placement);
    }

    s.header.dwSize = sizeof(s);
    s.header.dwSignature = kSignature;
    s.header.dwVersion = kVersion;
    return ValidateSettings(s);
}

INT_PTR CALLBACK HOSACOPageProc(HWND dialog, UINT message, WPARAM wParam, LPARAM lParam) {
    auto* context = reinterpret_cast<PAGE_CONTEXT*>(GetWindowLongPtrW(dialog, GWLP_USERDATA));
    switch (message) {
    case WM_INITDIALOG: {
        EnsureBrushes();
        auto* page = reinterpret_cast<PROPSHEETPAGEW*>(lParam);
        context = page ? reinterpret_cast<PAGE_CONTEXT*>(page->lParam) : nullptr;
        SetWindowLongPtrW(dialog, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(context));

        HOSACO_PRIVATE_DEVMODE defaults;
        SetDefaults(defaults);
        const auto& settings = context && context->settings ? *context->settings : defaults;

        if (context && context->kind == HOSACO_PAGE_KIND::Paper) {
            const wchar_t* materials[] = {L"General", L"Vinyl", L"Paper", L"Heat transfer", L"Other"};
            FillCombo(dialog, IDC_MATERIAL, materials, _countof(materials),
                static_cast<int>(settings.materialProfile));
            SetDlgItemInt(dialog, IDC_WIDTH, settings.mediaWidthMm, FALSE);
            SetDlgItemInt(dialog, IDC_LENGTH, settings.mediaLengthMm, FALSE);
            CheckDlgButton(dialog, IDC_MIRROR, settings.mirrorWidth ? BST_CHECKED : BST_UNCHECKED);
        } else if (context && context->kind == HOSACO_PAGE_KIND::Layout) {
            const wchar_t* rotations[] = {L"0° · Width X / Feed Y", L"90° clockwise"};
            const wchar_t* placements[] = {L"Start edge (head-stop origin)", L"Center on sheet", L"Fit to sheet"};
            FillCombo(dialog, IDC_ROTATION, rotations, _countof(rotations),
                settings.rotationDegrees == 90 ? 1 : 0);
            FillCombo(dialog, IDC_PLACEMENT, placements, _countof(placements),
                static_cast<int>(settings.placementMode));
            SetDlgItemInt(dialog, IDC_MARGIN, settings.marginMm, FALSE);
            SetDlgItemInt(dialog, IDC_XOFFSET, static_cast<UINT>(settings.offsetXmm), TRUE);
            SetDlgItemInt(dialog, IDC_YOFFSET, static_cast<UINT>(settings.offsetYmm), TRUE);
        } else {
            EnableWindow(GetDlgItem(dialog, IDC_SPEED), FALSE);
            EnableWindow(GetDlgItem(dialog, IDC_FORCE), FALSE);
        }

        UpdateLanguage(dialog, context ? context->persian : false,
            context ? context->kind : HOSACO_PAGE_KIND::Paper);
        return TRUE;
    }
    case WM_COMMAND:
        if (LOWORD(wParam) == IDC_LANGUAGE && HIWORD(wParam) == BN_CLICKED && context) {
            context->persian = !context->persian;
            UpdateLanguage(dialog, context->persian, context->kind);
            InvalidateRect(GetDlgItem(dialog, IDC_PREVIEW), nullptr, TRUE);
            return TRUE;
        }
        if (LOWORD(wParam) == IDC_WIDTH || LOWORD(wParam) == IDC_LENGTH ||
            LOWORD(wParam) == IDC_MARGIN || LOWORD(wParam) == IDC_XOFFSET ||
            LOWORD(wParam) == IDC_YOFFSET || LOWORD(wParam) == IDC_MIRROR ||
            LOWORD(wParam) == IDC_ROTATION || LOWORD(wParam) == IDC_PLACEMENT) {
            HWND preview = GetDlgItem(dialog, IDC_PREVIEW);
            if (preview) InvalidateRect(preview, nullptr, TRUE);
        }
        break;
    case WM_DRAWITEM:
        if (wParam == IDC_PREVIEW) {
            DrawPreview(reinterpret_cast<const DRAWITEMSTRUCT*>(lParam), dialog);
            return TRUE;
        }
        break;
    case WM_CTLCOLORSTATIC: {
        HDC dc = reinterpret_cast<HDC>(wParam);
        HWND control = reinterpret_cast<HWND>(lParam);
        const int id = GetDlgCtrlID(control);
        if (id == IDC_PROTOCOL_NOTE || id == IDC_PREVIEW_NOTE) {
            SetTextColor(dc, RGB(111, 126, 143));
            SetBkMode(dc, TRANSPARENT);
            return reinterpret_cast<INT_PTR>(GetSysColorBrush(COLOR_WINDOW));
        }
        SetTextColor(dc, RGB(38, 56, 76));
        SetBkMode(dc, TRANSPARENT);
        return reinterpret_cast<INT_PTR>(GetSysColorBrush(COLOR_WINDOW));
    }
    case WM_CTLCOLOREDIT: {
        HDC dc = reinterpret_cast<HDC>(wParam);
        SetTextColor(dc, RGB(29, 55, 84));
        SetBkColor(dc, RGB(247, 250, 253));
        return reinterpret_cast<INT_PTR>(g_editBrush ? g_editBrush : GetSysColorBrush(COLOR_WINDOW));
    }
    case WM_NOTIFY: {
        auto* notification = reinterpret_cast<NMHDR*>(lParam);
        if (notification && notification->code == PSN_APPLY) {
            if (!context || !context->settings) {
                SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_INVALID_NOCHANGEPAGE);
                return TRUE;
            }
            HOSACO_PRIVATE_DEVMODE candidate = *context->settings;
            if (!ReadSettingsFromDialog(dialog, candidate, context->kind)) {
                MessageBoxW(dialog,
                    L"Check custom media (width 30–630 mm, feed length 30–4980 mm), margin (0–100 mm), and offsets (±1000 mm).",
                    L"HOSACO Printer Properties", MB_OK | MB_ICONWARNING);
                SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_INVALID_NOCHANGEPAGE);
                return TRUE;
            }
            *context->settings = candidate;
            if (context->kind == HOSACO_PAGE_KIND::Paper && context->publicSettings) {
                if (candidate.mediaWidthMm <= 3276 && candidate.mediaLengthMm <= 3276) {
                    context->publicSettings->dmFields |= DM_PAPERWIDTH | DM_PAPERLENGTH;
                    context->publicSettings->dmPaperSize = DMPAPER_USER;
                    context->publicSettings->dmPaperWidth = static_cast<SHORT>(candidate.mediaWidthMm * 10);
                    context->publicSettings->dmPaperLength = static_cast<SHORT>(candidate.mediaLengthMm * 10);
                } else {
                    context->publicSettings->dmFields &= ~(DM_PAPERWIDTH | DM_PAPERLENGTH);
                }
            }
            SetWindowLongPtrW(dialog, DWLP_MSGRESULT, PSNRET_NOERROR);
            return TRUE;
        }
        break;
    }
    case WM_DESTROY:
        if (context) {
            delete context;
            SetWindowLongPtrW(dialog, GWLP_USERDATA, 0);
        }
        break;
    }
    return FALSE;
}

class HosacoPlugin final : public IPrintOemUI, public IPrintOemPrintTicketProvider {
public:
    HosacoPlugin() { InterlockedIncrement(&g_objectCount); }
    ~HosacoPlugin() { InterlockedDecrement(&g_objectCount); }

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (iid == IID_IUnknown || iid == IID_IPrintOemUI)
            *object = static_cast<IPrintOemUI*>(this);
        else if (iid == IID_IPrintOemPrintTicketProvider)
            *object = static_cast<IPrintOemPrintTicketProvider*>(this);
        else
            return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&references_)); }
    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG remaining = static_cast<ULONG>(InterlockedDecrement(&references_));
        if (!remaining) delete this;
        return remaining;
    }

    HRESULT STDMETHODCALLTYPE GetInfo(DWORD mode, PVOID buffer, DWORD size, PDWORD needed) override {
        if (!needed) return E_POINTER;
        *needed = sizeof(DWORD);
        if (!buffer || size < sizeof(DWORD)) return HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER);
        if (mode == OEMGI_GETSIGNATURE) *static_cast<DWORD*>(buffer) = kSignature;
        else if (mode == OEMGI_GETVERSION) *static_cast<DWORD*>(buffer) = kVersion;
        else { *needed = 0; return E_NOTIMPL; }
        return S_OK;
    }

    HRESULT STDMETHODCALLTYPE DevMode(DWORD mode, POEMDMPARAM p) override {
        if (!p) return E_POINTER;
        if (mode == OEMDM_SIZE) {
            p->cbBufSize = sizeof(HOSACO_PRIVATE_DEVMODE);
            return S_OK;
        }
        if (mode == OEMDM_DEFAULT) {
            if (!p->pOEMDMOut || p->cbBufSize < sizeof(HOSACO_PRIVATE_DEVMODE)) return E_INVALIDARG;
            SetDefaults(*reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(p->pOEMDMOut));
            return S_OK;
        }
        if (mode == OEMDM_CONVERT || mode == OEMDM_MERGE) {
            if (!p->pOEMDMOut || p->cbBufSize < sizeof(HOSACO_PRIVATE_DEVMODE)) return E_INVALIDARG;
            CopySettings(reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(p->pOEMDMOut),
                         reinterpret_cast<const HOSACO_PRIVATE_DEVMODE*>(p->pOEMDMIn));
            return S_OK;
        }
        return E_INVALIDARG;
    }

    HRESULT STDMETHODCALLTYPE PublishDriverInterface(IUnknown*) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE CommonUIProp(DWORD, POEMCUIPPARAM) override { return E_NOTIMPL; }

    HRESULT STDMETHODCALLTYPE DocumentPropertySheets(PPROPSHEETUI_INFO info, LPARAM lParam) override {
        UNREFERENCED_PARAMETER(lParam);
        if (!info || info->Version != PROPSHEETUI_INFO_VERSION) return E_INVALIDARG;
        switch (info->Reason) {
        case PROPSHEETUI_REASON_INIT: {
            auto* params = reinterpret_cast<POEMUIPSPARAM>(info->lParamInit);
            if (!params || !params->pOEMDM || !info->pfnComPropSheet) return E_POINTER;
            auto* settings = reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(params->pOEMDM);
            if (settings->header.dwSignature != kSignature) SetDefaults(*settings);

            struct PAGE_DEFINITION {
                UINT templateId;
                const wchar_t* title;
                HOSACO_PAGE_KIND kind;
            };
            const PAGE_DEFINITION pages[] = {
                {IDD_HOSACO_PAPER, L"HOSACO Paper/Quality", HOSACO_PAGE_KIND::Paper},
                {IDD_HOSACO_LAYOUT, L"HOSACO Layout", HOSACO_PAGE_KIND::Layout},
                {IDD_HOSACO_ADVANCED, L"HOSACO Advanced", HOSACO_PAGE_KIND::Advanced}
            };

            LONG_PTR lastAdded = 0;
            LONG_PTR firstAdded = 0;
            for (const auto& definition : pages) {
                auto* context = new (std::nothrow) PAGE_CONTEXT{
                    settings, params->pPublicDM, false, definition.kind};
                if (!context) return E_OUTOFMEMORY;

                PROPSHEETPAGEW page{};
                page.dwSize = sizeof(page);
                page.dwFlags = PSP_USETITLE;
                page.hInstance = g_instance;
                page.pszTemplate = MAKEINTRESOURCEW(definition.templateId);
                page.pszTitle = const_cast<LPWSTR>(definition.title);
                page.pfnDlgProc = HOSACOPageProc;
                page.lParam = reinterpret_cast<LPARAM>(context);

                lastAdded = info->pfnComPropSheet(info->hComPropSheet,
                    CPSFUNC_ADD_PROPSHEETPAGE, reinterpret_cast<LPARAM>(&page), 0);
                if (!lastAdded) {
                    delete context;
                    return E_FAIL;
                }
                if (!firstAdded) firstAdded = lastAdded;
            }
            // Open document properties on the HOSACO custom media page so a user can
            // enter the temporary sheet size without hunting through the tabs.
            info->pfnComPropSheet(info->hComPropSheet,
                CPSFUNC_SET_HSTARTPAGE, firstAdded, 0);
            info->Result = lastAdded;
            return S_OK;
        }
        case PROPSHEETUI_REASON_GET_INFO_HEADER: {
            auto* header = reinterpret_cast<PPROPSHEETUI_INFO_HEADER>(lParam);
            if (header) {
                header->pTitle = const_cast<LPWSTR>(L"HOSACO HC-630");
                info->Result = TRUE;
                return S_OK;
            }
            return E_POINTER;
        }
        case PROPSHEETUI_REASON_GET_ICON:
            info->Result = 0;
            return S_OK;
        case PROPSHEETUI_REASON_SET_RESULT:
            info->Result = reinterpret_cast<PSETRESULT_INFO>(lParam)->Result;
            return S_OK;
        case PROPSHEETUI_REASON_DESTROY:
            info->Result = TRUE;
            return S_OK;
        default:
            return E_NOTIMPL;
        }
    }

    HRESULT STDMETHODCALLTYPE DevicePropertySheets(PPROPSHEETUI_INFO, LPARAM) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE DevQueryPrintEx(POEMUIOBJ, PDEVQUERYPRINT_INFO, PDEVMODE, PVOID) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE DeviceCapabilities(POEMUIOBJ, HANDLE, PWSTR, WORD, PVOID, PDEVMODE, PVOID, DWORD, DWORD*) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE UpgradePrinter(DWORD, PBYTE) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE PrinterEvent(PWSTR, INT, DWORD, LPARAM) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE DriverEvent(DWORD, DWORD, LPBYTE, LPARAM) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE QueryColorProfile(HANDLE, POEMUIOBJ, PDEVMODE, PVOID, ULONG, VOID*, ULONG*, FLONG*) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE FontInstallerDlgProc(HWND, UINT, WPARAM, LPARAM) override { return E_NOTIMPL; }
    HRESULT STDMETHODCALLTYPE UpdateExternalFonts(HANDLE, HANDLE, PWSTR) override { return E_NOTIMPL; }

    HRESULT STDMETHODCALLTYPE GetSupportedVersions(HANDLE, INT** versions, INT* count) override {
        if (!versions || !count) return E_POINTER;
        *versions = static_cast<INT*>(CoTaskMemAlloc(sizeof(INT)));
        if (!*versions) return E_OUTOFMEMORY;
        (*versions)[0] = 1;
        *count = 1;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE BindPrinter(HANDLE, INT version, POEMPTOPTS options, INT* namespaceCount, BSTR** namespaces) override {
        if (!options || !namespaceCount || !namespaces) return E_POINTER;
        *namespaceCount = 0;
        *namespaces = nullptr;
        if (version != 1) return E_VERSION_NOT_SUPPORTED;
        *options = OEMPT_NOSNAPSHOT;
        auto* array = static_cast<BSTR*>(CoTaskMemAlloc(sizeof(BSTR)));
        if (!array) return E_OUTOFMEMORY;
        array[0] = SysAllocString(kPrivateNamespace);
        if (!array[0]) { CoTaskMemFree(array); return E_OUTOFMEMORY; }
        *namespaces = array;
        *namespaceCount = 1;
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE PublishPrintTicketHelperInterface(IUnknown*) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE QueryDeviceDefaultNamespace(BSTR* namespaceUri) override {
        if (!namespaceUri) return E_POINTER;
        *namespaceUri = SysAllocString(kPrivateNamespace);
        return *namespaceUri ? S_OK : E_OUTOFMEMORY;
    }
    HRESULT STDMETHODCALLTYPE ConvertPrintTicketToDevMode(IXMLDOMDocument2* ticket, ULONG cbDevmode,
        PDEVMODE publicMode, ULONG privateSize, PVOID privateMode) override {
        if (!ticket || !publicMode || !privateMode || privateSize < sizeof(HOSACO_PRIVATE_DEVMODE) ||
            cbDevmode < sizeof(DEVMODEW)) return E_INVALIDARG;
        auto* settings = reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(privateMode);
        if (settings->header.dwSignature != kSignature) SetDefaults(*settings);
        ReadPrivateTicketFeature(ticket, *settings);
        DWORD width = 0, length = 0;
        if (ParseTicketMediaSize(ticket, width, length)) {
            settings->mediaWidthMm = width;
            settings->mediaLengthMm = length;
        }
        if (!ValidateSettings(*settings)) SetDefaults(*settings);
        if (settings->mediaWidthMm <= 3276 && settings->mediaLengthMm <= 3276) {
            publicMode->dmFields |= DM_PAPERWIDTH | DM_PAPERLENGTH;
            publicMode->dmPaperSize = DMPAPER_USER;
            publicMode->dmPaperWidth = static_cast<SHORT>(settings->mediaWidthMm * 10);
            publicMode->dmPaperLength = static_cast<SHORT>(settings->mediaLengthMm * 10);
        } else {
            publicMode->dmFields &= ~(DM_PAPERWIDTH | DM_PAPERLENGTH);
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE ConvertDevModeToPrintTicket(ULONG cbDevmode, PDEVMODE publicMode,
        ULONG privateSize, PVOID privateMode, IXMLDOMDocument2* ticket) override {
        if (!publicMode || !privateMode || !ticket || privateSize < sizeof(HOSACO_PRIVATE_DEVMODE) ||
            cbDevmode < sizeof(DEVMODEW)) return E_INVALIDARG;
        auto* settings = reinterpret_cast<HOSACO_PRIVATE_DEVMODE*>(privateMode);
        if (settings->header.dwSignature != kSignature) SetDefaults(*settings);
        if ((publicMode->dmFields & DM_PAPERWIDTH) && publicMode->dmPaperWidth > 0)
            settings->mediaWidthMm = static_cast<DWORD>((publicMode->dmPaperWidth + 5) / 10);
        if ((publicMode->dmFields & DM_PAPERLENGTH) && publicMode->dmPaperLength > 0)
            settings->mediaLengthMm = static_cast<DWORD>((publicMode->dmPaperLength + 5) / 10);
        if (!ValidateSettings(*settings)) return E_INVALIDARG;
        HRESULT hr = SetPrivateTicketFeature(ticket, *settings);
        if (SUCCEEDED(hr)) hr = SetPageMediaSizeTicket(ticket, *settings);
        return hr;
    }
    HRESULT STDMETHODCALLTYPE CompletePrintCapabilities(IXMLDOMDocument2* ticket, IXMLDOMDocument2* capabilities) override {
        UNREFERENCED_PARAMETER(ticket);
        // The Unidrv GPD publishes its CUSTOMSIZE option and PageMediaSize
        // parameters. Do not append a duplicate keyword option here.
        return capabilities ? S_OK : E_POINTER;
    }
    HRESULT STDMETHODCALLTYPE ExpandIntentOptions(IXMLDOMDocument2*) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE ValidatePrintTicket(IXMLDOMDocument2* ticket) override {
        if (!ticket) return E_POINTER;
        HOSACO_PRIVATE_DEVMODE settings;
        SetDefaults(settings);
        if (ReadPrivateTicketFeature(ticket, settings) && !ValidateSettings(settings)) return E_INVALIDARG;
        return S_OK;
    }

private:
    volatile LONG references_{1};
};

class HosacoClassFactory final : public IClassFactory {
public:
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (iid == IID_IUnknown || iid == IID_IClassFactory) *object = static_cast<IClassFactory*>(this);
        else return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return static_cast<ULONG>(InterlockedIncrement(&references_)); }
    ULONG STDMETHODCALLTYPE Release() override {
        const ULONG remaining = static_cast<ULONG>(InterlockedDecrement(&references_));
        if (!remaining) delete this;
        return remaining;
    }
    HRESULT STDMETHODCALLTYPE CreateInstance(IUnknown* outer, REFIID iid, void** object) override {
        if (!object) return E_POINTER;
        *object = nullptr;
        if (outer) return CLASS_E_NOAGGREGATION;
        auto* plugin = new (std::nothrow) HosacoPlugin();
        if (!plugin) return E_OUTOFMEMORY;
        const HRESULT hr = plugin->QueryInterface(iid, object);
        plugin->Release();
        return hr;
    }
    HRESULT STDMETHODCALLTYPE LockServer(BOOL lock) override {
        if (lock) InterlockedIncrement(&g_serverLocks);
        else InterlockedDecrement(&g_serverLocks);
        return S_OK;
    }
private:
    volatile LONG references_{1};
};

} // namespace

extern "C" BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        g_instance = instance;
        DisableThreadLibraryCalls(instance);
    } else if (reason == DLL_PROCESS_DETACH) {
        if (g_whiteBrush) DeleteObject(g_whiteBrush);
        if (g_navyBrush) DeleteObject(g_navyBrush);
        if (g_editBrush) DeleteObject(g_editBrush);
        g_whiteBrush = g_navyBrush = g_editBrush = nullptr;
    }
    return TRUE;
}

extern "C" HRESULT WINAPI HosacoDllGetClassObject(REFCLSID clsid, REFIID iid, void** object) {
    if (!object) return E_POINTER;
    *object = nullptr;
    if (clsid != CLSID_OEMUI && clsid != CLSID_OEMPTPROVIDER) return CLASS_E_CLASSNOTAVAILABLE;
    auto* factory = new (std::nothrow) HosacoClassFactory();
    if (!factory) return E_OUTOFMEMORY;
    const HRESULT hr = factory->QueryInterface(iid, object);
    factory->Release();
    return hr;
}

extern "C" HRESULT WINAPI HosacoDllCanUnloadNow() {
    return (g_objectCount == 0 && g_serverLocks == 0) ? S_OK : S_FALSE;
}

extern "C" __declspec(dllexport) HRESULT WINAPI HosacoVerifyPlugin() {
    if (!g_instance ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_PAPER), RT_DIALOG) ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_LAYOUT), RT_DIALOG) ||
        !FindResourceW(g_instance, MAKEINTRESOURCEW(IDD_HOSACO_ADVANCED), RT_DIALOG))
        return HRESULT_FROM_WIN32(ERROR_RESOURCE_DATA_NOT_FOUND);

    HRESULT init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    const bool uninitialize = SUCCEEDED(init);
    if (FAILED(init) && init != RPC_E_CHANGED_MODE) return init;
    IClassFactory* factory = nullptr;
    HRESULT hr = HosacoDllGetClassObject(CLSID_OEMUI, IID_IClassFactory, reinterpret_cast<void**>(&factory));
    if (FAILED(hr) || !factory) {
        if (uninitialize) CoUninitialize();
        return FAILED(hr) ? hr : E_FAIL;
    }
    IPrintOemUI* ui = nullptr;
    hr = factory->CreateInstance(nullptr, IID_IPrintOemUI, reinterpret_cast<void**>(&ui));
    if (SUCCEEDED(hr) && ui) {
        OEMDMPARAM param{};
        HOSACO_PRIVATE_DEVMODE settings{};
        param.cbBufSize = sizeof(settings);
        param.pOEMDMOut = &settings;
        hr = ui->DevMode(OEMDM_DEFAULT, &param);
        if (SUCCEEDED(hr) && (settings.mediaWidthMm != 630 || settings.mediaLengthMm != 1000 ||
                              settings.mirrorWidth != 1 || settings.marginMm != 0))
            hr = E_FAIL;
        IPrintOemPrintTicketProvider* provider = nullptr;
        if (SUCCEEDED(hr)) hr = ui->QueryInterface(IID_IPrintOemPrintTicketProvider, reinterpret_cast<void**>(&provider));
        if (SUCCEEDED(hr) && provider) {
            INT* versions = nullptr;
            INT count = 0;
            hr = provider->GetSupportedVersions(nullptr, &versions, &count);
            if (SUCCEEDED(hr) && (count != 1 || !versions || versions[0] != 1)) hr = E_FAIL;
            if (versions) CoTaskMemFree(versions);

            IXMLDOMDocument2* ticket = nullptr;
            if (SUCCEEDED(hr)) hr = CoCreateInstance(CLSID_DOMDocument60, nullptr, CLSCTX_INPROC_SERVER,
                IID_IXMLDOMDocument2, reinterpret_cast<void**>(&ticket));
            if (SUCCEEDED(hr) && ticket) {
                const wchar_t* xml = L"<psf:PrintTicket xmlns:psf='http://schemas.microsoft.com/windows/2003/08/printing/printschemaframework' xmlns:psk='http://schemas.microsoft.com/windows/2003/08/printing/printschemakeywords' xmlns:xsi='http://www.w3.org/2001/XMLSchema-instance' xmlns:xsd='http://www.w3.org/2001/XMLSchema'/>";
                BSTR markup = SysAllocString(xml);
                VARIANT_BOOL loaded = VARIANT_FALSE;
                if (!markup) hr = E_OUTOFMEMORY;
                else {
                    hr = ticket->loadXML(markup, &loaded);
                    SysFreeString(markup);
                    if (SUCCEEDED(hr) && loaded != VARIANT_TRUE) hr = E_FAIL;
                }
                if (SUCCEEDED(hr)) {
                    settings.mediaWidthMm = 630;
                    settings.mediaLengthMm = 4980;
                    settings.marginMm = 12;
                    settings.offsetXmm = -7;
                    settings.offsetYmm = 31;
                    settings.rotationDegrees = 90;
                    settings.placementMode = 2;
                    settings.materialProfile = 3;
                    settings.mirrorWidth = 0;
                    DEVMODEW publicMode{};
                    publicMode.dmSize = sizeof(publicMode);
                    hr = provider->ConvertDevModeToPrintTicket(sizeof(publicMode), &publicMode,
                        sizeof(settings), &settings, ticket);
                }
                if (SUCCEEDED(hr)) {
                    SetDefaults(settings);
                    DEVMODEW publicMode{};
                    publicMode.dmSize = sizeof(publicMode);
                    hr = provider->ConvertPrintTicketToDevMode(ticket, sizeof(publicMode), &publicMode,
                        sizeof(settings), &settings);
                }
                if (SUCCEEDED(hr) && (settings.mediaWidthMm != 630 || settings.mediaLengthMm != 4980 ||
                    settings.marginMm != 12 || settings.offsetXmm != -7 || settings.offsetYmm != 31 ||
                    settings.rotationDegrees != 90 || settings.placementMode != 2 ||
                    settings.materialProfile != 3 || settings.mirrorWidth != 0)) hr = E_FAIL;
                if (ticket) ticket->Release();
            }
            provider->Release();
        }
        ui->Release();
    }
    factory->Release();
    if (uninitialize) CoUninitialize();
    return hr;
}
