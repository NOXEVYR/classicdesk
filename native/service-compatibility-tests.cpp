#include "service-compatibility.h"
#include <cassert>
#include <cwchar>
int main() {
    using ClassicDeskService::CompatibilityDecision;
    const std::wstring a(64,L'a'),b(64,L'b');
    auto check=[](const wchar_t* actual,const wchar_t* expected){assert(std::wcscmp(actual,expected)==0);};
    check(CompatibilityDecision(false,1,true,a,a),L"compatibility-unverified");
    check(CompatibilityDecision(true,2,true,a,a),L"compatibility-unverified");
    check(CompatibilityDecision(true,1,false,a,a),L"compatibility-unverified");
    check(CompatibilityDecision(true,1,true,L"",a),L"compatibility-unverified");
    check(CompatibilityDecision(true,1,true,a,L""),L"compatibility-unavailable");
    check(CompatibilityDecision(true,1,true,a,b),L"compatibility-changed");
    check(CompatibilityDecision(true,1,true,a,a),L"compatible");
    check(CompatibilityDecision(false,1,true,a,L""),L"compatibility-unverified");
    using namespace ClassicDeskService;
    auto boot=[&](std::initializer_list<const wchar_t*> sequence,const wchar_t* expected,unsigned wait) {
        auto it=sequence.begin();
        unsigned elapsed=0;
        auto result=CheckNormalBoot([&]{assert(it!=sequence.end());return *it++;},
            [&](unsigned ms){assert(ms==(elapsed?750u:250u));elapsed+=ms;});
        check(result,expected);
        assert(it==sequence.end() && elapsed==wait);
    };
    auto unavailable=L"compatibility-unavailable";
    boot({L"compatible"},L"compatible",0);
    boot({L"compatibility-changed"},L"compatibility-changed",0);
    boot({L"compatibility-unverified"},L"compatibility-unverified",0);
    boot({unavailable,L"compatible"},L"compatible",250);
    boot({unavailable,L"compatibility-changed"},L"compatibility-changed",250);
    boot({unavailable,unavailable,L"compatible"},L"compatible",1000);
    boot({unavailable,unavailable,unavailable},unavailable,1000);
    assert(!DisableAfterRejection(unavailable));
    assert(DisableAfterRejection(L"compatibility-changed"));
    assert(DisableAfterRejection(L"compatibility-unverified"));
    assert(!ClassicDeskService::IsFingerprint(std::wstring(64,L'g')));
    assert(!ClassicDeskService::IsFingerprint(std::wstring(63,L'a')));
    assert(!ClassicDeskService::IsFingerprint(std::wstring(64,L'A')));
}
