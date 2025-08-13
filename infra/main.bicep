@description('Location for all resources')
param location string = resourceGroup().location

@description('Base name prefix for resources (alphanumeric, 3-20)')
param namePrefix string

@description('SKU for Azure OpenAI (Cognitive Services). Use standard tiers that support OpenAI in the selected region (e.g., S0).')
param openAiSkuName string = 'S0'

@description('App Service Plan SKU (Linux). Examples: B1, P1v3')
param appServiceSkuName string = 'B1'

@description('Python version for App Service Linux')
param pythonVersion string = 'Python|3.12'

@description('Streamlit port')
param streamlitPort int = 8501

@description('Azure OpenAI API version to use from the app')
param azureOpenAiApiVersion string = '2024-08-01-preview'

@description('Azure OpenAI deployment name to use from the app (create separately in the Azure OpenAI Studio)')
param azureOpenAiDeployment string

@minLength(3)
@maxLength(24)
@description('Globally unique storage account name (lowercase, letters and numbers only). If not provided, one will be generated from prefix.')
param storageAccountName string

var tags = {
  project: 'ai-vision-manufacturing-agent'
  environment: 'dev'
}

// Storage Account
resource stg 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: storageAccountName
  location: location
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    publicNetworkAccess: 'Enabled'
  }
  tags: tags
}

// Blob service + container for images (optional container to store uploaded images)
resource stgBlob 'Microsoft.Storage/storageAccounts/blobServices@2023-05-01' = {
  name: '${stg.name}/default'
  properties: {}
}

resource imagesContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-05-01' = {
  name: '${stg.name}/default/images'
  properties: {
    publicAccess: 'None'
  }
  dependsOn: [ stgBlob ]
}

// Azure OpenAI (Cognitive Services)
resource aoai 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: '${namePrefix}-aoai'
  location: location
  kind: 'OpenAI'
  sku: {
    name: openAiSkuName
  }
  properties: {
    publicNetworkAccess: 'Enabled'
    // Disable local auth if you plan to use managed identity exclusively
    // disableLocalAuth: true
  }
  tags: tags
}

// App Service Plan (Linux)
resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: '${namePrefix}-plan'
  location: location
  sku: {
    name: appServiceSkuName
    tier: contains(appServiceSkuName, 'P') ? 'PremiumV3' : contains(appServiceSkuName, 'B') ? 'Basic' : 'Standard'
    size: appServiceSkuName
    capacity: 1
  }
  properties: {
    reserved: true // Linux
  }
  tags: tags
}

// Web App (Linux) to run Streamlit
resource app 'Microsoft.Web/sites@2024-04-01' = {
  name: '${namePrefix}-app'
  location: location
  properties: {
    httpsOnly: true
    serverFarmId: plan.id
    siteConfig: {
      linuxFxVersion: pythonVersion
      appSettings: [
        { name: 'WEBSITES_PORT', value: string(streamlitPort) }
        { name: 'SCM_DO_BUILD_DURING_DEPLOYMENT', value: '1' }
        // Azure OpenAI settings consumed by the app
        { name: 'AZURE_OPENAI_ENDPOINT', value: aoai.properties.endpoint }
        { name: 'AZURE_OPENAI_API_VERSION', value: azureOpenAiApiVersion }
        { name: 'AZURE_OPENAI_DEPLOYMENT', value: azureOpenAiDeployment }
        // Storage (optional): either use connection string or managed identity with Blob SDK
        // { name: 'AZURE_STORAGE_ACCOUNT', value: stg.name }
        // { name: 'AZURE_STORAGE_BLOB_CONTAINER', value: 'images' }
      ]
    }
  }
  tags: tags
}

// Output useful values
output storageAccountId string = stg.id
output storageBlobEndpoint string = stg.properties.primaryEndpoints.blob
output azureOpenAiEndpoint string = aoai.properties.endpoint
output appServiceName string = app.name
output appServiceDefaultHost string = app.properties.defaultHostName
