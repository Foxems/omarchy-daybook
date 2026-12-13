// Civil holiday dates, not substitute days or regional closures.
function holidays(country,year) {
  const result = {}
  function add(month,day,label) {
    const key = new Date(Date.UTC(year,month-1,day)).toISOString().slice(0,10)
    result[key] = label
  }
  if (country === "CZ") {
    add(1,1,"Nový rok")
    add(5,1,"Svátek práce")
    add(5,8,"Den vítězství")
    add(7,5,"Cyril a Metoděj")
    add(7,6,"Den upálení mistra Jana Husa")
    add(9,28,"Den české státnosti")
    add(10,28,"Den vzniku samostatného československého státu")
    add(11,17,"Den boje za svobodu a demokracii")
    add(12,24,"Štědrý den")
    add(12,25,"První svátek vánoční")
    add(12,26,"Druhý svátek vánoční")
    // Gregorian computus (Meeus/Jones/Butcher).
    const a = year%19, b = Math.floor(year/100), c = year%100
    const f = Math.floor((b+8)/25)
    const h = (19*a+b-Math.floor(b/4)-Math.floor((b-f+1)/3)+15)%30
    const l = (32+2*(b%4)+2*Math.floor(c/4)-h-c%4)%7
    const n = h+l-7*Math.floor((a+11*h+22*l)/451)+114
    add(Math.floor(n/31),n%31-1,"Velký pátek")
    add(Math.floor(n/31),n%31+2,"Velikonoční pondělí")
  } else if (country === "US") {
    function nth(m,d,n) { return 1+(d-new Date(Date.UTC(year,m-1,1)).getUTCDay()+7)%7+7*(n-1) }
    add(1,1,"New Year's Day")
    add(1,nth(1,1,3),"Martin Luther King Jr. Day")
    add(2,nth(2,1,3),"Washington's Birthday")
    add(5,nth(5,1,5)>31 ? nth(5,1,4) : nth(5,1,5),"Memorial Day")
    add(6,19,"Juneteenth")
    add(7,4,"Independence Day")
    add(9,nth(9,1,1),"Labor Day")
    add(10,nth(10,1,2),"Columbus Day")
    add(11,11,"Veterans Day")
    add(11,nth(11,4,4),"Thanksgiving")
    add(12,25,"Christmas Day")
  }
  return result
}
if (typeof module !== "undefined") module.exports = {holidays}
