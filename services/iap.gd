class_name Iap
extends Node
## Satın alma arayüzü. Mağaza bağlanana kadar kapalıdır ve düğmeleri görünmez.
## Android'de Google Play Billing, iOS'ta StoreKit bu sınıfın yerine geçer; web'de satış yok.

signal bought(product: String)

const NO_ADS: String = "no_ads"
const COSMETICS: String = "cosmetic_pack"

var test: bool = false # yalnız ?deneme adresinde: gerçek ödeme olmadan alınmış sayar


func available() -> bool:
	return test


func buy(product: String) -> void:
	if test:
		bought.emit.call_deferred(product)


func restore() -> void:
	pass
