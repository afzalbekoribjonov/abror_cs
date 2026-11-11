/// Pul doim BUTUN so'mda yuritiladi.
///
/// Narx "eni × bo'yi × 1 m² narxi" bilan hisoblanganda kasr chiqadi
/// (masalan 171 247,6). Ekranda u yaxlitlanib "171 248" ko'rinadi. Agar
/// hisob kasr bilan davom etsa, ekranda "Qoldiq: 1 so'm" turgan holda
/// aslida 0,6 so'm qoladi va 1 so'm kiritilsa "qoldiqdan ko'p" xatoligi
/// chiqadi. Shu sabab har bir pul qiymati ekrandagi kabi yaxlitlanadi -
/// hisob va ko'rinish doim bir xil bo'ladi.
///
/// Yaxlitlash `formatAmount` bilan bir xil qoidada (0,5 dan yuqorisi
/// yuqoriga).
double som(double value) => value.roundToDouble();

/// Bir so'mdan kam qoldiq - qoldiq emas (kasr qoldig'i).
bool hasMoney(double value) => som(value) >= 1;
