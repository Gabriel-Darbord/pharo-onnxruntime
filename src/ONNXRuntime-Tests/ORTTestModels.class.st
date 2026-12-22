"
I hold the small models that the tests run. Each class method answers the bytes of one model. The script scripts/test_models.py prints them, and says what each model does.

Example:

	ORTSession onBytes: ORTTestModels arithmetic do: [ :session | session inputs ]
"
Class {
	#name : 'ORTTestModels',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'models' }
ORTTestModels class >> arithmetic [

	^ 'CAoSDnRlc3RfbW9kZWxzLnB5IgtvcmcuZXhhbXBsZSgHMhNBZGRzIGFuZCBtdWx0aXBsaWVzOqsBChAKAWEKAWISA3N1bSIDQWRkChQKAWEKAWISB3Byb2R1Y3QiA011bBIKYXJpdGhtZXRpY1IJVHdvIG5vZGVzWhcKAWESEgoQCAESDAoGEgRyb3dzCgIIAloXCgFiEhIKEAgBEgwKBhIEcm93cwoCCAJiGQoDc3VtEhIKEAgBEgwKBhIEcm93cwoCCAJiHQoHcHJvZHVjdBISChAIARIMCgYSBHJvd3MKAggCQgQKABASQg4KCmFpLm9ubngubWwQA3IQCgZhdXRob3ISBm5vYm9keXISCgVwbGFjZRIJZMOpasOgIHZ1' base64Decoded
]

{ #category : 'models' }
ORTTestModels class >> defaultInput [

	^ 'CAo6pQEKFwoBeAoFc2NhbGUSBnNjYWxlZCIDTXVsChgKBnNjYWxlZAoGb2Zmc2V0EgF5IgNBZGQSDWRlZmF1bHRfaW5wdXQqFggCEAEiCAAAIEEAAKBBQgZvZmZzZXQqEQgBEAEiBAAAAEBCBXNjYWxlWg8KAXgSCgoICAESBAoCCAJaFAoGb2Zmc2V0EgoKCAgBEgQKAggCYg8KAXkSCgoICAESBAoCCAJCBAoAEBJCDgoKYWkub25ueC5tbBAD'
		  base64Decoded
]

{ #category : 'models' }
ORTTestModels class >> otherOutputs [

	^ 'CAo6kwIKFAoBeBIFZGVuc2UiCElkZW50aXR5CiMKAXgKAXgSCHNlcXVlbmNlIhFTZXF1ZW5jZUNvbnN0cnVjdAo6CgF4EgRtYXBzIgZaaXBNYXAqGwoSY2xhc3NsYWJlbHNfaW50NjRzQABAAaABBzoKYWkub25ueC5tbAoXCgF4EghvcHRpb25hbCIIT3B0aW9uYWwSDW90aGVyX291dHB1dHNaEwoBeBIOCgwIARIICgIIAQoCCAJiFwoFZGVuc2USDgoMCAESCAoCCAEKAggCYhQKCHNlcXVlbmNlEggiBgoECgIIAWIYCgRtYXBzEhAiDgoMKgoIBxIGCgQIARIAYhQKCG9wdGlvbmFsEghKBgoECgIIAUIECgAQEkIOCgphaS5vbm54Lm1sEAM=' base64Decoded
]

{ #category : 'models' }
ORTTestModels class >> reshape [

	^ 'CAo6YgogCgRkYXRhCgVzaGFwZRIIcmVzaGFwZWQiB1Jlc2hhcGUSB3Jlc2hhcGVaEAoEZGF0YRIICgYIARICCgBaEQoFc2hhcGUSCAoGCAcSAgoAYhAKCHJlc2hhcGVkEgQKAggBQgQKABASQg4KCmFpLm9ubngubWwQAw==' base64Decoded
]

{ #category : 'models' }
ORTTestModels class >> sequenceInput [

	^ 'CAo6hQEKKRIEemVybyIIQ29uc3RhbnQqFwoFdmFsdWUqCxAHOgEAQgR6ZXJvoAEECiMKCHNlcXVlbmNlCgR6ZXJvEgVmaXJzdCIKU2VxdWVuY2VBdBIOc2VxdWVuY2VfaW5wdXRaFAoIc2VxdWVuY2USCCIGCgQKAggBYg0KBWZpcnN0EgQKAggBQgQKABASQg4KCmFpLm9ubngubWwQAw==' base64Decoded
]

{ #category : 'models' }
ORTTestModels class >> strings [

	^ 'CAo6PQoWCgR0ZXh0EgRzYW1lIghJZGVudGl0eRIHc3RyaW5nc1oMCgR0ZXh0EgQKAggIYgwKBHNhbWUSBAoCCAhCBAoAEBJCDgoKYWkub25ueC5tbBAD' base64Decoded
]
