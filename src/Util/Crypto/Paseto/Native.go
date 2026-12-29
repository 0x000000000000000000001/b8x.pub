package Util_Crypto_Paseto_Native

import (
	"encoding/hex"
	"encoding/json"
	"errors"
	"regexp"
	"strconv"
	"time"

	"github.com/vk-rv/pvx"
)

type nativeClaims map[string]any

func (c nativeClaims) Valid() error {
	if rawExp, ok := c["exp"]; ok {
		if expStr, ok := rawExp.(string); ok {
			t, err := time.Parse(time.RFC3339, expStr)
			if err != nil {
				return err
			}
			if time.Now().After(t) {
				return errors.New("paseto token expired")
			}
		}
	}
	return nil
}

func EncryptV3LocalJson(keyStr string, payloadJson string, expiresInStr string) string {
	if len(keyStr) != 64 {
		return "ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)"
	}
	key, err := hex.DecodeString(keyStr)
	if err != nil || len(key) != 32 {
		return "ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)"
	}
	claims := make(nativeClaims)
	if err := json.Unmarshal([]byte(payloadJson), &claims); err != nil {
		return "ERR:" + err.Error()
	}
	claims["iat"] = time.Now().UTC().Format(time.RFC3339)
	setNativeExpiration(claims, expiresInStr)
	tok, err := pvx.NewPV3Local().Encrypt(pvx.NewSymmetricKey(key, pvx.Version3), claims)
	if err != nil {
		return "ERR:" + err.Error()
	}
	return "OK:" + tok
}

func setNativeExpiration(claims nativeClaims, expiresIn string) {
	matches := regexp.MustCompile(`^(\d+)([hdms])$`).FindStringSubmatch(expiresIn)
	if len(matches) != 3 {
		return
	}
	value, _ := strconv.Atoi(matches[1])
	duration := time.Duration(value)
	switch matches[2] {
	case "h":
		duration *= time.Hour
	case "d":
		duration *= 24 * time.Hour
	case "m":
		duration *= time.Minute
	case "s":
		duration *= time.Second
	}
	claims["exp"] = time.Now().UTC().Add(duration).Format(time.RFC3339)
}

func DecryptV3LocalJson(keyStr string, token string) string {
	if len(keyStr) != 64 {
		return "ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)"
	}
	key, err := hex.DecodeString(keyStr)
	if err != nil || len(key) != 32 {
		return "ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)"
	}
	claims := make(nativeClaims)
	if err := pvx.NewPV3Local().Decrypt(token, pvx.NewSymmetricKey(key, pvx.Version3)).ScanClaims(&claims); err != nil {
		return "ERR:" + err.Error()
	}
	out, err := json.Marshal(claims)
	if err != nil {
		return "ERR:" + err.Error()
	}
	return "OK:" + string(out)
}

