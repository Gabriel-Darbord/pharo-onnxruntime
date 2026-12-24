"
I multiply sparse feature rows by dense weights. Each row has three features. #denseScores uses the same weights and rows as a control.

Example:

	ORTFeatureScores scores = ORTFeatureScores denseScores
"
Class {
	#name : 'ORTFeatureScores',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Examples',
	#package : 'ONNXRuntime-Examples'
}

{ #category : 'examples' }
ORTFeatureScores class >> denseScores [

	^ #( #( 2 0 1 ) #( 0 4 0 ) ) collect: [ :row | { (row first * 3 - row second + (row last * 2)) } ]
]

{ #category : 'model' }
ORTFeatureScores class >> model [
	"The graph made by product() in scripts/sparse_reference.py."

	^ 'CAo6aQotCgFBCgFCEgFZIhNTcGFyc2VUb0RlbnNlTWF0TXVsOg1jb20ubWljcm9zb2Z0EgVwcm9iZVoPCgFBEgpCCAgBEgQKAAoAWg8KAUISCgoICAESBAoACgBiDwoBWRIKCggIARIECgAKAEIECgAQEkIRCg1jb20ubWljcm9zb2Z0EAE='
		  base64Decoded
]

{ #category : 'examples' }
ORTFeatureScores class >> scores [

	| rows |
	rows := ORTSparseData
		        csr: #( 2 3 )
		        type: #float
		        values: #( 2 1 4 )
		        columns: #( 0 2 1 )
		        offsets: #( 0 2 3 ).
	^ ORTSession onBytes: self model do: [ :session |
			  (session evaluate: {
					   ('A' -> rows).
					   ('B' -> #( #( 3 ) #( -1 ) #( 2 ) )) }) at: 'Y' ]
]
