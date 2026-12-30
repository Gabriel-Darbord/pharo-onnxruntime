"
I read the C header of ONNX Runtime and write the generated methods of ORTApiDeclarations, so that no position in the function table and no value of an enumeration is typed by hand.

I understand only what the header uses: the macros that declare an entry of the struct OrtApi, plain function pointers, and enumerations. Any other declaration is an error, never a guess.

Example, with the directory `include` of an archive of the release:

	(ORTHeaderReader readDirectory: '/path/to/onnxruntime/include' asFileReference) install

Instance variables:
- source: the text of the headers, without its comments and preprocessor lines
- digest: the SHA-256 of onnxruntime_c_api.h, in hexadecimal
"
Class {
	#name : 'ORTHeaderReader',
	#superclass : 'Object',
	#instVars : [
		'source',
		'digest'
	],
	#category : 'ONNXRuntime-Development',
	#package : 'ONNXRuntime-Development'
}

{ #category : 'accessing' }
ORTHeaderReader class >> digestOf: bytes [
	"The SHA-256 of a header, in hexadecimal. The archives for Windows end the lines of the same header with CR LF, so I leave the CR out."

	^ (SHA256 hashMessage: (bytes copyWithout: Character cr asInteger)) hex
]

{ #category : 'instance creation' }
ORTHeaderReader class >> readDirectory: aDirectory [
	"Read the two headers that declare the function table and the error codes."

	| header |
	header := aDirectory / 'onnxruntime_c_api.h' binaryReadStreamDo: [ :stream | stream upToEnd ].
	^ self new
		  read: header utf8Decoded , (aDirectory / 'onnxruntime_error_code.h') contents;
		  digest: (self digestOf: header);
		  yourself
]

{ #category : 'header' }
ORTHeaderReader >> apiVersion [

	| stream |
	stream := source readStream.
	stream upToAll: '#define ORT_API_VERSION '.
	^ Integer readFrom: stream
]

{ #category : 'entries' }
ORTHeaderReader >> argumentsIn: aString [
	"The texts between the commas of the first parentheses, except the commas inside other parentheses."

	| depth argument arguments |
	depth := 0.
	argument := WriteStream on: String new.
	arguments := OrderedCollection new.
	(aString readStream
		 upTo: $(;
		 upToEnd) do: [ :char |
			char = $( ifTrue: [ depth := depth + 1 ].
			char = $) ifTrue: [ depth := depth - 1 ].
			(depth < 0 or: [ depth = 0 and: [ char = $, ] ])
				ifTrue: [
						arguments add: argument contents trimBoth.
						argument reset.
						depth < 0 ifTrue: [
								^ arguments = (OrderedCollection with: 'void')
									  ifTrue: [ #(  ) ]
									  ifFalse: [ arguments ] ] ]
				ifFalse: [ argument nextPut: char ] ].
	self error: 'Parentheses are not closed: ' , aString
]

{ #category : 'header' }
ORTHeaderReader >> bodyOf: aDeclaration [
	"The text between the braces that follow a declaration."

	| stream |
	stream := source readStream.
	(stream upToAll: aDeclaration , ' {') size = source size ifTrue: [ self error: aDeclaration , ' is not in the header' ].
	^ stream upTo: $}
]

{ #category : 'writing' }
ORTHeaderReader >> compile: aSelector answering: anExpression [

	ORTApiDeclarations class
		compile: (String streamContents: [ :stream |
					 stream
						 nextPutAll: aSelector;
						 cr;
						 tab;
						 nextPutAll: '"Written by ORTHeaderReader: do not edit."';
						 cr;
						 cr;
						 tab;
						 nextPutAll: '^ ';
						 nextPutAll: anExpression ])
		classified: 'generated'
]

{ #category : 'entries' }
ORTHeaderReader >> declarationOf: anEntry [
	"The name of an entry, what it returns and its arguments, in the words of ORTApiEntry."

	| parts |
	(anEntry beginsWith: 'ORT_API2_STATUS(') ifTrue: [
			parts := self argumentsIn: anEntry.
			^ self name: parts first return: 'status' arguments: parts allButFirst ].
	(anEntry beginsWith: 'ORT_CLASS_RELEASE(') ifTrue: [
			parts := self argumentsIn: anEntry.
			^ self name: 'Release' , parts first return: 'void' arguments: { ('Ort{1}* input' format: parts) } ].
	(anEntry beginsWith: 'ORT_API_T(') ifTrue: [
			parts := self argumentsIn: anEntry.
			^ self name: parts second return: (self returnTypeFrom: parts first) arguments: (parts allButFirst: 2) ].
	^ self functionPointerDeclarationOf: anEntry
]

{ #category : 'header' }
ORTHeaderReader >> declarationsOf: aStructure [

	^ (self entriesOf: aStructure) collect: [ :each | self declarationOf: each ]
]

{ #category : 'accessing' }
ORTHeaderReader >> digest: aString [

	digest := aString
]

{ #category : 'header' }
ORTHeaderReader >> entriesOf: aStructure [
	"One line per function pointer of a structure, in its order."

	^ ((self bodyOf: 'struct ' , aStructure) substrings: ';')
		  collect: [ :each | (each substrings: String space , String tab) joinUsing: ' ' ]
		  thenReject: [ :each | each isEmpty ]
]

{ #category : 'header' }
ORTHeaderReader >> enumeration: aName [
	"The names of an enumeration with their values. A name without a value follows the one before."

	| next |
	next := 0.
	^ (((self bodyOf: 'typedef enum ' , aName) substrings: ',')
		   collect: [ :each | each trimBoth ]
		   thenReject: [ :each | each isEmpty ]) collect: [ :each |
			  | words value |
			  words := each substrings: ' ='.
			  value := words size = 1
				           ifTrue: [ next ]
				           ifFalse: [ self integerFrom: words last ].
			  next := value + 1.
			  {
				  words first.
				  value } ]
]

{ #category : 'writing' }
ORTHeaderReader >> enumerationNames [
	"The enumerations that the binding uses."

	^ #( 'ONNXTensorElementDataType' 'ONNXType' 'OrtErrorCode' 'OrtLoggingLevel' 'GraphOptimizationLevel' 'ExecutionMode' )
]

{ #category : 'writing' }
ORTHeaderReader >> enumerationsSource [

	^ String streamContents: [ :stream |
			  stream nextPutAll: '#('.
			  self enumerationNames do: [ :name |
					  stream
						  cr;
						  tab;
						  tab;
						  nextPut: $(;
						  print: name.
					  (self enumeration: name) do: [ :pair |
							  stream
								  cr;
								  tab;
								  tab;
								  tab;
								  print: pair first;
								  space;
								  print: pair second ].
					  stream nextPut: $) ].
			  stream nextPut: $) ]
]

{ #category : 'entries' }
ORTHeaderReader >> functionPointerDeclarationOf: anEntry [
	"Such as: const char*(ORT_API_CALL* GetErrorMessage)(const OrtStatus* status)"

	| stream return name |
	stream := anEntry readStream.
	return := stream upToAll: '(ORT_API_CALL* '.
	stream atEnd ifTrue: [ self error: 'Not understood: ' , anEntry ].
	name := stream upTo: $).
	^ self name: name return: (self returnTypeFrom: return) arguments: (self argumentsIn: stream upToEnd)
]

{ #category : 'writing' }
ORTHeaderReader >> install [
	"Write the generated methods of ORTApiDeclarations."

	self
		compile: 'apiVersion' answering: self apiVersion printString;
		compile: 'headerDigest' answering: digest printString;
		compile: 'baseEntries' answering: ((self declarationsOf: 'OrtApiBase') joinUsing: String cr) printString;
		compile: 'entries' answering: ((self declarationsOf: 'OrtApi') joinUsing: String cr) printString;
		compile: 'enumerations' answering: self enumerationsSource.
	ORTApiEntry reset
]

{ #category : 'header' }
ORTHeaderReader >> integerFrom: aString [

	^ (aString beginsWith: '0x')
		  ifTrue: [ Integer readFrom: (aString allButFirst: 2) base: 16 ]
		  ifFalse: [ aString asInteger ifNil: [ self error: aString , ' is not a number' ] ]
]

{ #category : 'types' }
ORTHeaderReader >> isEnumeration: aName [

	^ source includesSubstring: ('enum {1} \{' format: { aName })
]

{ #category : 'types' }
ORTHeaderReader >> isFunctionType: aName [
	"Such as: typedef void (*OrtThreadWorkerFn)(void* ort_worker_fn_param);"

	^ #( '(*{1})(' '(ORT_API_CALL* {1})(' ) anySatisfy: [ :pattern | source includesSubstring: (pattern format: { aName }) ]
]

{ #category : 'reading' }
ORTHeaderReader >> isIgnored: aLine [
	"Preprocessor lines say nothing here, but for the one that gives the version of the API."

	^ (aLine trimLeft beginsWith: '#') and: [ (aLine includesSubstring: 'ORT_API_VERSION ') not ]
]

{ #category : 'entries' }
ORTHeaderReader >> name: aName return: aReturnType arguments: aCollection [

	^ {
		  aName.
		  aReturnType } , (aCollection collect: [ :each | self typeOf: each named: true ]) joinUsing: ' '
]

{ #category : 'reading' }
ORTHeaderReader >> read: aString [

	source := String streamContents: [ :stream |
			          (self withoutBlockComments: aString) linesDo: [ :line |
					          (self isIgnored: line) ifFalse: [
							          stream
								          nextPutAll: (self withoutLineComment: line);
								          space ] ] ]
]

{ #category : 'types' }
ORTHeaderReader >> returnTypeFrom: aString [

	(aString includesSubstring: 'OrtStatus*') ifTrue: [ ^ 'status' ].
	aString trimBoth = 'void' ifTrue: [ ^ 'void' ].
	^ (aString includes: $*)
		  ifTrue: [ '*' ]
		  ifFalse: [ self typeOf: aString named: false ]
]

{ #category : 'types' }
ORTHeaderReader >> sizeOf: aType [

	^ #( 'bool' 1 'float' 4 'int32' 4 'uint32' 4 'int64' 8 'uint64' 8 ) asOrderedCollection in: [ :all |
		  all at: (all indexOf: aType) + 1 ]
]

{ #category : 'types' }
ORTHeaderReader >> typeNamed: aName [
	"The word for a type that the header itself defines."

	(self isEnumeration: aName) ifTrue: [ ^ 'int32' ].
	(self isFunctionType: aName) ifTrue: [ ^ '*' ].
	self error: 'Unknown type ' , aName
]

{ #category : 'types' }
ORTHeaderReader >> typeOf: aCDeclaration named: aBoolean [
	"The word for a C type. A pointer to items of a known size says the size: *8 for int64_t*."

	| text depth words base |
	text := aCDeclaration copyWithRegex: '_[A-Z][A-Za-z_]*_(\([^)]*\))?' matchesReplacedWith: ''.
	(text includesSubstring: '(*') ifTrue: [ ^ '*' ].
	depth := text occurrencesOf: $*.
	(text includes: $[) ifTrue: [ depth := depth + 1 ].
	words := (text substrings: ' *[]') reject: [ :each | #( 'const' 'enum' 'struct' ) includes: each ].
	(aBoolean and: [ words size > 1 ]) ifTrue: [ words := words allButLast ].
	words size = 1 ifFalse: [ self error: 'Not understood: ' , aCDeclaration ].
	base := words first.
	depth > 1 ifTrue: [ ^ '*8' ].
	depth = 0 ifTrue: [ ^ self valueTypes at: base ifAbsent: [ self typeNamed: base ] ].
	^ self valueTypes at: base ifPresent: [ :type | '*' , (self sizeOf: type) printString ] ifAbsent: [
			  (self isEnumeration: base)
				  ifTrue: [ '*4' ]
				  ifFalse: [ '*' ] ]
]

{ #category : 'types' }
ORTHeaderReader >> valueTypes [
	"The words for the C types whose size is known, on a 64-bit platform."

	^ {
		  ('size_t' -> 'uint64').
		  ('uint64_t' -> 'uint64').
		  ('int64_t' -> 'int64').
		  ('uint32_t' -> 'uint32').
		  ('int32_t' -> 'int32').
		  ('int' -> 'int32').
		  ('float' -> 'float').
		  ('bool' -> 'bool') } asDictionary
]

{ #category : 'reading' }
ORTHeaderReader >> withoutBlockComments: aString [

	| input |
	input := aString readStream.
	^ String streamContents: [ :output |
			  [ input atEnd ] whileFalse: [
					  output nextPutAll: (input upToAll: '/*').
					  input upToAll: '*/' ] ]
]

{ #category : 'reading' }
ORTHeaderReader >> withoutLineComment: aLine [

	| index |
	index := aLine indexOfSubCollection: '//'.
	^ index = 0
		  ifTrue: [ aLine ]
		  ifFalse: [ aLine first: index - 1 ]
]
