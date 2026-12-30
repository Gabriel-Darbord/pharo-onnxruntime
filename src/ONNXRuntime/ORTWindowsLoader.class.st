"
I ask Windows to load a library from its file, and find a function in it.

Windows has an older onnxruntime.dll of its own in its system directory. Asked for a name alone, it looks at the libraries that are loaded, then beside the program, and then there. So I always give the full path, and when that file cannot be loaded, I say why and try nothing else.

The libraries that the file needs are searched beside it, beside the VM and in the system directory, but not in the directories of PATH.

Example:

	ORTWindowsLoader new
		addressOf: 'OrtGetApiBase'
		in: 'C:\onnxruntime\lib\onnxruntime.dll' asFileReference
		ifRefused: [ :reason | self error: reason ]
"
Class {
	#name : 'ORTWindowsLoader',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Native',
	#package : 'ONNXRuntime',
	#tag : 'Native'
}

{ #category : 'loading' }
ORTWindowsLoader >> addressOf: aName in: aFile ifRefused: aBlock [
	"Load the file and answer where the function is, or the value of the block for the reason.
	The functions are found first: finding one changes the last error of Windows."

	| pointer load find free lastError path name library address |
	pointer := TFBasicType pointer.
	load := self
		        function: 'LoadLibraryExW'
		        with: {
				        pointer.
				        pointer.
				        TFBasicType uint32 }
		        returning: pointer.
	find := self
		        function: 'GetProcAddress'
		        with: {
				        pointer.
				        pointer }
		        returning: pointer.
	free := self function: 'FreeLibrary' with: { pointer } returning: TFBasicType sint32.
	lastError := self function: 'GetLastError' with: #(  ) returning: TFBasicType uint32.
	path := self pathOf: aFile.
	name := aName utf8Encoded copyWith: 0.
	library := self run: load with: {
			           path tfPointerAddress.
			           ExternalAddress null.
			           self flags }.
	library isNull ifTrue: [ ^ aBlock value: (self reasonOf: (self run: lastError with: #(  ))) ].
	address := self run: find with: {
			           library.
			           name tfPointerAddress }.
	address isNull ifFalse: [ ^ address ].
	self run: free with: { library }.
	^ aBlock value: 'it has no function ' , aName
]

{ #category : 'private' }
ORTWindowsLoader >> flags [
	"LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR, for the directory of the file, and LOAD_LIBRARY_SEARCH_DEFAULT_DIRS, for the one of the program and the one of the system."

	^ 16r100 bitOr: 16r1000
]

{ #category : 'private' }
ORTWindowsLoader >> fullNameOf: aString [
	"With the letter of the disk. Windows wants it with the flags that I use."

	| find name buffer size |
	find := self
		        function: 'GetFullPathNameW'
		        with: {
				        TFBasicType pointer.
				        TFBasicType uint32.
				        TFBasicType pointer.
				        TFBasicType pointer }
		        returning: TFBasicType uint32.
	name := self utf16From: aString.
	buffer := ByteArray new: 65536.
	size := self run: find with: {
			        name tfPointerAddress.
			        (buffer size // 2).
			        buffer tfPointerAddress.
			        ExternalAddress null }.
	^ self utf16Encoder decodeBytes: (buffer first: size * 2)
]

{ #category : 'private' }
ORTWindowsLoader >> function: aName with: parameterTypes returning: aType [

	^ TFExternalFunction
		  fromAddress: (ExternalAddress loadSymbol: aName module: 'kernel32.dll')
		  definition: (TFFunctionDefinition parameterTypes: parameterTypes returnType: aType)
]

{ #category : 'private' }
ORTWindowsLoader >> pathOf: aFile [
	"Windows adds the extension .dll to a name that has none, unless a dot ends the name."

	| name |
	name := self fullNameOf: aFile fullName.
	(aFile basename includes: $.) ifFalse: [ name := name copyWith: $. ].
	^ self utf16From: name
]

{ #category : 'private' }
ORTWindowsLoader >> reasonOf: anError [

	anError = 126 ifTrue: [
			^ 'Windows does not find a library that it needs. The official releases need the Microsoft Visual C++ Redistributable, which Microsoft gives at https://aka.ms/vs/17/release/vc_redist.{1}.exe'
				  format: { ORTBinaryFormat thisTarget substrings last } ].
	anError = 193 ifTrue: [ ^ 'Windows says that it is no valid library' ].
	^ 'Windows gives the error {1}, {2}' format: {
			  anError.
			  (OSPlatform current getErrorMessage: anError) trimBoth }
]

{ #category : 'private' }
ORTWindowsLoader >> run: aFunction with: arguments [

	^ TFSameThreadRunner uniqueInstance invokeFunction: aFunction withArguments: arguments
]

{ #category : 'private' }
ORTWindowsLoader >> utf16Encoder [

	^ ZnUTF16Encoder new
		  beLittleEndian;
		  yourself
]

{ #category : 'private' }
ORTWindowsLoader >> utf16From: aString [

	^ (self utf16Encoder encodeString: (aString copyWith: Character null)) asByteArray
]
