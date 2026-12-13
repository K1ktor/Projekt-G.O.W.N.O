-- Rejestr serwisów. Serwisy odwołują się do siebie przez Registry.X dopiero w Init/Start/runtime,
-- nigdy na górze pliku (unikamy cyklicznych require).
return {} :: { [string]: any }
